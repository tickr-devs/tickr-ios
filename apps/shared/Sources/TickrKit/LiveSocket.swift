import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// How one live socket ended.
public enum LiveEnd: Error, Equatable, Sendable {
  /// The bot refused the upgrade with this HTTP status (and its `Retry-After`, when it gave one).
  case refused(status: Int, retryAfter: Int?)
  /// The bot closed the socket with this close code.
  case closed(code: Int)
  /// The connection was lost with no close from the bot (network gone, bot restarted, app silent).
  case lost
}

/// One open WebSocket: text frames in and out. Behind a protocol so tests drive the socket.
public protocol LiveWire: Sendable {
  func send(_ text: String) async throws
  /// The next text frame; throws `LiveEnd` once the socket is over.
  func receive() async throws -> String
  /// Close the socket from this side; a `receive` waiting then throws.
  func close()
}

/// Opens live sockets: the upgrade request goes out at once, its answer arrives with the first
/// `receive`.
public protocol LiveDialer: Sendable {
  func open(_ request: URLRequest) -> any LiveWire
}

/// Live sockets of `URLSession` (`URLSessionWebSocketTask`).
public struct SessionDialer: LiveDialer {
  /// The largest frame the app takes: a whole document of any route (a day's flow is the largest).
  static let maximumMessageBytes = 16 * 1024 * 1024

  let session: URLSession

  public init(session: URLSession) {
    self.session = session
  }

  public func open(_ request: URLRequest) -> any LiveWire {
    let task = session.webSocketTask(with: request)
    task.maximumMessageSize = Self.maximumMessageBytes
    task.resume()
    return SessionWire(task: task)
  }
}

struct SessionWire: LiveWire {
  /// The HTTP status of an accepted upgrade.
  static let switchingProtocols = 101

  let task: URLSessionWebSocketTask

  func send(_ text: String) async throws {
    do {
      try await task.send(.string(text))
    } catch {
      throw end()
    }
  }

  func receive() async throws -> String {
    while true {
      let message: URLSessionWebSocketTask.Message
      do {
        message = try await task.receive()
      } catch {
        throw end()
      }
      switch message {
      case .string(let text): return text
      case .data(let data): if let text = String(bytes: data, encoding: .utf8) { return text }
      @unknown default: continue
      }
    }
  }

  func close() {
    task.cancel(with: .normalClosure, reason: nil)
  }

  /// Why the task is over: the bot's close code, else the upgrade's refusal, else a lost link.
  private func end() -> LiveEnd {
    if task.closeCode != .invalid { return .closed(code: task.closeCode.rawValue) }
    if let http = task.response as? HTTPURLResponse, http.statusCode != Self.switchingProtocols {
      let retry = http.value(forHTTPHeaderField: APIClient.retryAfterHeader).flatMap { Int($0) }
      return .refused(status: http.statusCode, retryAfter: retry)
    }
    return .lost
  }
}

/// The app's one live socket to the bot (GET /live, docs/api.md "Live socket"), while the app is
/// in front and signed in. It is the `APITransport` of every signed-in `APIClient`: a read or a
/// command goes over the socket as a request frame and its reply comes back as the HTTP answer
/// the route would have given, so no call site changes. A GET of a watched route is answered from
/// the route's last pushed document, which is the only way that route is read: no polling. Sign-in,
/// renewal, sign-out, pairing, push tokens and app support stay HTTP (`http`).
///
/// The upgrade never goes out without a valid access token (the bot counts every refused token
/// against this network). A 401 renews the token once and tries once more; a second one stops the
/// socket until the next `start`. Closes and refusals act as docs/api.md says; anything else
/// reconnects after 1, 2, 4, 8, 16, then every 30 s, with jitter.
public actor LiveSocket: APITransport {
  /// One watched GET route under the app's name for it (1-128 of `A-Z a-z 0-9 . _ : -`).
  public struct Watch: Hashable, Sendable {
    public let name: String
    public let path: String

    public init(name: String, path: String) {
      self.name = name
      self.path = path
    }
  }

  /// The socket's route, under the bot's address.
  static let route = "live"
  /// The routes that stay HTTP: they make or give up the credential, or run in the background.
  static let pairPath = "/pair"
  static let httpRoutes: Set<String> = [
    APIClient.sessionPath, APIClient.refreshPath, APIClient.appSupportPath, APIClient.pushTokenPath, pairPath,
  ]
  /// Seconds before each reconnect after a lost socket, the last one repeating.
  static let backoffSeconds: [Double] = [1, 2, 4, 8, 16, 30]
  /// Each wait is moved by up to this share either way, so devices do not reconnect in step.
  static let jitterShare = 0.2
  /// A socket that stayed up this many seconds starts the backoff over.
  static let steadySeconds: Double = 60
  /// Beats without any frame after which the link counts as dead and is closed.
  static let silentBeats: Double = 3
  /// Seconds to wait for the bot's hello: for the upgrade's answer, and for a request sent
  /// while the socket connects.
  static let connectSeconds: Double = 10
  /// Refused tokens in a row after which the socket stops until the next `start`.
  static let authFailureLimit = 2
  /// HTTP statuses of the upgrade's refusals (docs/api.md).
  static let unauthorized = 401
  static let forbidden = 403
  static let conflict = 409
  static let tooMany = 429
  /// Close codes of the bot (docs/api.md "Live socket").
  static let accessExpired = 4401
  static let revoked = 4403
  static let replaced = 4409
  static let appTooOld = 4426
  static let tooManyFrames = 4429
  /// Ids of the app's frames: a prefix and a running number.
  static let requestPrefix = "r-"
  static let watchPrefix = "w-"

  private let baseURL: URL
  private let session: BotSession
  private let dialer: any LiveDialer
  /// Where the routes that stay HTTP go.
  private let http: any APITransport
  private let sleep: @Sendable (Double) async throws -> Void
  /// A number in -1...1 for the jitter.
  private let random: @Sendable () -> Double
  private let now: @Sendable () -> Date

  private var runner: Task<Void, Never>?
  /// Which `start` the running loop belongs to, so a loop that ends after a newer start keeps it.
  private var runs = 0
  /// The backoff wait in progress, if any.
  private var pausing: Task<Void, Never>?
  /// Stopped, or halted by the bot (a refused token twice, a replaced or too busy socket): no
  /// socket until `start`, so nothing asks the bot again on its own.
  private var held = false
  /// Counts sockets, so the end of an older one never clears a newer one.
  private var sockets = 0
  private var wire: (any LiveWire)?
  private var hello: LiveHelloV1?
  private var lastFrameAt = Date.distantPast
  private var counter = 0
  private var replies: [String: CheckedContinuation<LiveReplyV1, any Error>] = [:]
  private var waiting: [UUID: CheckedContinuation<Void, any Error>] = [:]
  private var owners: [String: [Watch]] = [:]
  /// The last document of each watch, with the epoch it came in.
  private var docs: [String: (epoch: String, doc: LiveDocV1)] = [:]
  /// The time of each watch's last build the bot named (doc or beat).
  private var builds: [String: Date] = [:]
  /// Each owner's change streams: told when one of the owner's watches changed.
  private var listeners: [UUID: (owner: String, continuation: AsyncStream<Void>.Continuation)] = [:]
  /// Reads of a watched route waiting for its first document, by the watch's name.
  private var awaitingDoc: [String: [UUID: CheckedContinuation<Void, any Error>]] = [:]

  public init(
    baseURL: URL, session: BotSession, dialer: any LiveDialer, http: any APITransport,
    sleep: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) },
    random: @escaping @Sendable () -> Double = { Double.random(in: -1...1) },
    now: @escaping @Sendable () -> Date = { Date() }
  ) {
    self.baseURL = baseURL
    self.session = session
    self.dialer = dialer
    self.http = http
    self.sleep = sleep
    self.random = random
    self.now = now
  }

  // MARK: Life

  /// Connect now (the app came to front); also undoes a stop. Nothing when already running.
  public func start() {
    held = false
    launch()
  }

  /// Close the socket and stay closed until `start` (the app went to the background).
  public func stop() {
    held = true
    runner?.cancel()
    runner = nil
    wire?.close()
  }

  /// Close the socket and forget every document (the device signed out); the next watch or
  /// request connects again once a sign-in gives a token.
  public func reset() {
    stop()
    held = false
    docs = [:]
    builds = [:]
  }

  private func launch() {
    guard runner == nil, !held else { return }
    runs += 1
    let run = runs
    runner = Task { await self.run(run) }
  }

  /// Pull to refresh on a screen whose reads `owners` follow: on an open socket the bot sends
  /// those owners' documents again (their watches are dropped and set anew, so none is skipped as
  /// unchanged); a socket waiting to reconnect connects at once. A socket the bot held (a refused
  /// token, a replaced or too busy socket) or one waiting out the bot's `Retry-After` stays as it
  /// is, so a pull never adds a refused try.
  public func refresh(_ owners: [String]) {
    guard isOpen else {
      pausing?.cancel()
      launch()
      return
    }
    let names = Set(owners.flatMap { self.owners[$0] ?? [] }.map(\.name))
    guard !names.isEmpty else { return }
    docs = docs.filter { !names.contains($0.key) }
    let frames = [watchFrame(without: names), watchFrame()].compactMap { $0 }
    Task {
      for frame in frames { await self.transmit(frame, failing: nil) }
    }
  }

  /// Whether the socket is open and the bot said hello.
  public var isOpen: Bool { wire != nil && hello != nil }

  private func run(_ run: Int) async {
    var attempt = 0
    var refusedTokens = 0
    var halted = false
    while !Task.isCancelled {
      guard let token = try? await session.accessToken() else { break }
      let opened = now()
      let (end, greeted) = await connect(token)
      if greeted { refusedTokens = .zero }
      if now().timeIntervalSince(opened) >= Self.steadySeconds { attempt = .zero }
      guard !Task.isCancelled else { break }
      switch end {
      case .refused(Self.unauthorized, _):
        refusedTokens += 1
        guard refusedTokens < Self.authFailureLimit else {
          halted = true
          break
        }
        await session.rejected(token)
        continue
      case .closed(Self.accessExpired):
        await session.rejected(token)
        continue
      case .closed(Self.revoked):
        await session.rejected(token)
        halted = true
      case .refused(Self.conflict, _), .closed(Self.appTooOld):
        Task { @MainActor in Container.shared.appUpdateGate().refused() }
        halted = true
      case .refused(Self.forbidden, _), .closed(Self.replaced), .closed(Self.tooManyFrames):
        halted = true
      case .refused(Self.tooMany, let retryAfter?):
        try? await sleep(Double(retryAfter))
        continue
      default:
        await pause(backoff(attempt))
        attempt += 1
        continue
      }
      break
    }
    if runs == run {
      runner = nil
      if halted { held = true }
    }
    for (_, waiter) in waiting { waiter.resume(throwing: URLError(.notConnectedToInternet)) }
    waiting = [:]
  }

  /// One socket from its upgrade to its end, and whether the bot said hello on it.
  private func connect(_ token: String) async -> (LiveEnd, Bool) {
    var request = URLRequest(url: baseURL.appendingPathComponent(Self.route))
    request.setValue("\(APIClient.bearerScheme) \(token)", forHTTPHeaderField: APIClient.authorizationHeader)
    APIClient.nameBuild(&request)
    let wire = dialer.open(request)
    sockets += 1
    let socket = sockets
    self.wire = wire
    hello = nil
    lastFrameAt = now()
    var greeted = false
    let watchdog = Task { await self.closeWhenSilent(wire) }
    defer {
      watchdog.cancel()
      if sockets == socket {
        self.wire = nil
        hello = nil
        for (_, reply) in replies { reply.resume(throwing: URLError(.networkConnectionLost)) }
        replies = [:]
        if greeted { notifyAll() }
      }
    }
    do {
      while true {
        let text = try await wire.receive()
        guard sockets == socket else { return (.lost, greeted) }
        handle(text)
        greeted = greeted || hello != nil
      }
    } catch let end as LiveEnd {
      return (end, greeted)
    } catch {
      return (.lost, greeted)
    }
  }

  /// Close `wire` once nothing came for a few beats (before the hello: for `connectSeconds`).
  private func closeWhenSilent(_ wire: any LiveWire) async {
    while !Task.isCancelled {
      let limit = silenceLimit()
      try? await sleep(limit)
      guard !Task.isCancelled else { return }
      if now().timeIntervalSince(lastFrameAt) >= silenceLimit() {
        wire.close()
        return
      }
    }
  }

  private func silenceLimit() -> Double {
    guard let hello else { return Self.connectSeconds }
    return NSDecimalNumber(decimal: hello.beatSeconds.value).doubleValue * Self.silentBeats
  }

  /// The wait before a reconnect, which a pull to refresh cuts short (`refresh`).
  private func pause(_ seconds: Double) async {
    let wait = Task { _ = try? await self.sleep(seconds) }
    pausing = wait
    await wait.value
    pausing = nil
  }

  private func backoff(_ attempt: Int) -> Double {
    let base = Self.backoffSeconds[min(attempt, Self.backoffSeconds.count - 1)]
    return base * (1 + Self.jitterShare * random())
  }

  // MARK: Frames

  private func handle(_ text: String) {
    lastFrameAt = now()
    guard let frame = try? Wire.decoder().decode(LiveFrame.self, from: Data(text.utf8)) else { return }
    switch frame {
    case .hello(let hello):
      self.hello = hello
      sendWatches()
      for (_, waiter) in waiting { waiter.resume() }
      waiting = [:]
    case .reply(let reply):
      replies.removeValue(forKey: reply.id)?.resume(returning: reply)
    case .doc(let doc):
      take(doc)
    case .beat(let beat):
      for item in beat.fresh where builds[item.watch].map({ item.builtAt.date > $0 }) ?? true {
        builds[item.watch] = item.builtAt.date
        notify(item.watch)
      }
    case .unknown:
      return
    }
  }

  private func take(_ doc: LiveDocV1) {
    guard let epoch = hello?.epoch, watched().contains(where: { $0.name == doc.watch }) else { return }
    if let held = docs[doc.watch], held.epoch == epoch, doc.rev <= held.doc.rev { return }
    docs[doc.watch] = (epoch, doc)
    builds[doc.watch] = doc.builtAt.date
    notify(doc.watch)
  }

  private func notify(_ name: String) {
    for (_, listener) in listeners where owners[listener.owner]?.contains(where: { $0.name == name }) == true {
      listener.continuation.yield()
    }
    for (_, waiter) in awaitingDoc.removeValue(forKey: name) ?? [:] { waiter.resume() }
  }

  /// Every owner reads again: the socket ended, so its documents no longer answer.
  private func notifyAll() {
    for (_, listener) in listeners { listener.continuation.yield() }
    for (_, waiters) in awaitingDoc {
      for (_, waiter) in waiters { waiter.resume(throwing: URLError(.networkConnectionLost)) }
    }
    awaitingDoc = [:]
  }

  private func nextId(_ prefix: String) -> String {
    counter += 1
    return "\(prefix)\(counter)"
  }

  private func transmit(_ text: String, failing id: String?) async {
    do {
      guard let wire else { throw URLError(.networkConnectionLost) }
      try await wire.send(text)
    } catch {
      if let id { replies.removeValue(forKey: id)?.resume(throwing: URLError(.networkConnectionLost)) }
    }
  }

  // MARK: Watches

  /// Watch `watches` for `owner` (a screen's model), replacing what it watched before. The socket
  /// watches every owner's routes; each new document or newer build is told on `updates()` by name.
  public func watch(owner: String, _ watches: [Watch]) {
    launch()
    guard owners[owner] != watches else { return }
    owners[owner] = watches.isEmpty ? nil : watches
    let names = Set(watched().map(\.name))
    docs = docs.filter { names.contains($0.key) }
    builds = builds.filter { names.contains($0.key) }
    sendWatches()
  }

  /// Ticks once whenever one of `owner`'s watches got a new document or a newer build, or the
  /// socket ended (then every read of the owner fails until it is back). Ticks that come while
  /// the owner is still reading collapse into one.
  public func changes(owner: String) -> AsyncStream<Void> {
    let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let id = UUID()
    listeners[id] = (owner, continuation)
    continuation.onTermination = { _ in Task { await self.dropListener(id) } }
    return stream
  }

  /// When the bot last built watch `name`'s document; nil before the first.
  public func builtAt(_ name: String) -> Date? { builds[name] }

  private func dropListener(_ id: UUID) {
    listeners[id] = nil
  }

  private func watched() -> [Watch] {
    var seen: Set<String> = []
    return owners.keys.sorted().flatMap { owners[$0] ?? [] }.filter { seen.insert($0.name).inserted }
  }

  private func sendWatches() {
    guard let frame = watchFrame() else { return }
    Task { await self.transmit(frame, failing: nil) }
  }

  /// The watch frame of every owner's watches but `dropped`; nil before the hello.
  private func watchFrame(without dropped: Set<String> = []) -> String? {
    guard let epoch = hello?.epoch, wire != nil else { return nil }
    let items = watched().filter { !dropped.contains($0.name) }.map { watch in
      let have = docs[watch.name].flatMap { held in
        held.epoch == epoch && held.doc.status == APIClient.ok
          ? LiveHaveV1(epoch: epoch, sha256: held.doc.sha256) : nil
      }
      return LiveWatchItemV1(watch: watch.name, path: watch.path, have: have)
    }
    guard let data = try? Wire.encoder().encode(LiveWatchV1(id: nextId(Self.watchPrefix), watches: items)) else {
      return nil
    }
    return String(bytes: data, encoding: .utf8)
  }

  // MARK: APITransport

  public func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    guard let url = request.url, let path = route(of: url), !Self.httpRoutes.contains(url.path),
      let method = request.httpMethod.flatMap(LiveMethod.init(rawValue:)) else {
      return try await http.response(to: request)
    }
    launch()
    try await ready()
    if method == .get, let watch = watched().first(where: { $0.path == path }) {
      if docs[watch.name] == nil { try await firstDoc(watch.name) }
      if let held = docs[watch.name] {
        return try answer(url, status: held.doc.status, retryAfter: nil, body: held.doc.body)
      }
    }
    let body = try request.httpBody.map { try Wire.decoder().decode(JSONValue.self, from: $0) }
    let id = nextId(Self.requestPrefix)
    let frame = LiveRequestV1(id: id, method: method, path: path,
      key: request.value(forHTTPHeaderField: APIClient.idempotencyKeyHeader), body: body)
    let data = try Wire.encoder().encode(frame)
    let text = String(decoding: data, as: UTF8.self)
    let reply = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<LiveReplyV1, any Error>) in
      replies[id] = continuation
      Task { await self.transmit(text, failing: id) }
    }
    return try answer(url, status: reply.status, retryAfter: reply.retryAfterSeconds, body: reply.body)
  }

  /// A request sent while the socket is down never left this device.
  public func answerOnce(to request: URLRequest) async throws -> (Data, URLResponse) {
    do {
      return try await response(to: request)
    } catch let error as URLError where error.code == .notConnectedToInternet {
      throw UnsentRequest(error)
    }
  }

  /// The route with its query as the URL carries them, when `url` is under the bot's address.
  private func route(of url: URL) -> String? {
    url.host == baseURL.host ? Self.route(of: url) : nil
  }

  /// The route of `url` with its query, as a request frame and a watch name it.
  static func route(of url: URL) -> String {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.path }
    return parts.percentEncodedQuery.map { "\(parts.percentEncodedPath)?\($0)" } ?? parts.percentEncodedPath
  }

  private func answer(_ url: URL, status: Int, retryAfter: Int?, body: JSONValue) throws -> (Data, URLResponse) {
    let headers = retryAfter.map { [APIClient.retryAfterHeader: String($0)] }
    guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers) else {
      throw URLError(.badServerResponse)
    }
    return (try body.data(), response)
  }

  /// Wait for the bot's hello, at most `connectSeconds`; a socket that is not running fails at once.
  private func ready() async throws {
    if isOpen { return }
    guard runner != nil else { throw URLError(.notConnectedToInternet) }
    let id = UUID()
    let timeout = Task {
      try await self.sleep(Self.connectSeconds)
      self.expire(id)
    }
    defer { timeout.cancel() }
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
      waiting[id] = continuation
    }
  }

  /// Wait for watch `name`'s first document, at most `connectSeconds`; then the read goes as a
  /// request.
  private func firstDoc(_ name: String) async throws {
    let id = UUID()
    let timeout = Task {
      try await self.sleep(Self.connectSeconds)
      self.awaitingDoc[name]?.removeValue(forKey: id)?.resume()
    }
    defer { timeout.cancel() }
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
      awaitingDoc[name, default: [:]][id] = continuation
    }
  }

  private func expire(_ id: UUID) {
    waiting.removeValue(forKey: id)?.resume(throwing: URLError(.notConnectedToInternet))
  }
}
