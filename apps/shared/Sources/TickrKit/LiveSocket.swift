import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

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
public actor LiveSocket {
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
  /// The route that pairs a device with a code.
  static let pairPath = "/pair"
  /// The routes that stay HTTP: they make or give up the credential, or run in the background
  /// (the push tokens, and the Live Activity the iPhone reads while it leaves the front).
  static let httpRoutes: Set<String> = [
    APIClient.sessionPath, APIClient.refreshPath, APIClient.appSupportPath, APIClient.pushTokenPath, pairPath,
    APIClient.liveActivityPath,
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

  /// Where the socket goes when the sign-in named no bot of its own (`BotTokens.bot`).
  let baseURL: URL
  let session: BotSession
  private let dialer: any LiveDialer
  /// Where the routes that stay HTTP go.
  let http: any APITransport
  let sleep: @Sendable (Double) async throws -> Void
  /// A number in -1...1 for the jitter.
  private let random: @Sendable () -> Double
  let now: @Sendable () -> Date

  var runner: Task<Void, Never>?
  /// Which `start` the running loop belongs to, so a loop that ends after a newer start keeps it.
  private var runs = 0
  /// The backoff wait in progress, if any.
  private var pausing: Task<Void, Never>?
  /// Stopped, or halted by the bot (a refused token twice, a replaced or too busy socket): no
  /// socket until `start`, so nothing asks the bot again on its own.
  private var held = false
  /// Stopped by the app (it went to the background): a read asked meanwhile waits for the next
  /// `start`, since coming back to the front starts the screens' reads and the socket together.
  var away = false
  /// The last front or background change taken (`scene`).
  private var sceneStep = 0
  /// Counts sockets, so the end of an older one never clears a newer one.
  /// The number of the current socket; a request is sent only on the socket it was asked on.
  var sockets = 0
  var wire: (any LiveWire)?
  /// The bot the current socket goes to.
  var dialed: URL?
  var hello: LiveHelloV1?
  var lastFrameAt = Date.distantPast
  var counter = 0
  var replies: [String: CheckedContinuation<LiveReplyV1, any Error>] = [:]
  var waiting: [UUID: CheckedContinuation<Void, any Error>] = [:]
  var owners: [String: [Watch]] = [:]
  /// The last document of each watch, with the epoch it came in and the path it answers.
  var docs: [String: (epoch: String, path: String, doc: LiveDocV1)] = [:]
  /// The watches whose held document the bot sent or named fresh on this socket: only those
  /// answer a read. A document kept from an earlier socket, or one a pull asked again, waits.
  var confirmed: Set<String> = []
  /// Watches whose path changed on this socket, or whose patch did not apply: their frames in
  /// flight are about the old document, so none is taken until the bot replied to the watch frame
  /// that set them anew.
  var settling: Set<String> = []
  /// The id of the last watch frame sent.
  var lastWatchId: String?
  /// The time of each watch's last build the bot named (doc or beat).
  var builds: [String: Date] = [:]
  /// Each owner's change streams: told when one of the owner's watches changed.
  var listeners: [UUID: (owner: String, continuation: AsyncStream<Void>.Continuation)] = [:]
  /// Reads of a watched route waiting for its first document, by the watch's name.
  var awaitingDoc: [String: [UUID: CheckedContinuation<Void, any Error>]] = [:]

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
    away = false
    launch()
  }

  /// The app's front or background, as its `step`-th change: `start` or `stop`. The app asks from
  /// separate tasks that may run out of order; a change older than the last one taken is dropped,
  /// so a quick background-and-front never leaves the socket stopped in front.
  public func scene(active: Bool, step: Int) {
    guard step > sceneStep else { return }
    sceneStep = step
    if active { start() } else { stop() }
  }

  /// Close the socket and stay closed until `start` (the app went to the background).
  public func stop() {
    held = true
    away = true
    runner?.cancel()
    runner = nil
    wire?.close()
  }

  /// Close the socket and forget every document (the device signed out); the next watch or
  /// request connects again once a sign-in gives a token.
  public func reset() {
    stop()
    held = false
    away = false
    docs = [:]
    confirmed = []
    builds = [:]
  }

  func launch() {
    guard runner == nil, !held else { return }
    runs += 1
    let run = runs
    runner = Task { await self.run(run) }
  }

  /// Pull to refresh on a screen whose reads `owners` follow: on an open socket the bot sends
  /// those owners' documents again (their watches are dropped and set anew, so none is skipped as
  /// unchanged); the documents held meanwhile stay shown, and a read waits for the new ones. A
  /// socket waiting to reconnect connects at once. A socket the bot held (a refused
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
    askAgain(names)
  }

  /// Whether the socket is open and the bot said hello.
  public var isOpen: Bool { wire != nil && hello != nil }

  /// What the run does after a socket ends.
  private enum Next {
    /// Connect again at once (a renewed token, or after the bot's `Retry-After`).
    case again
    /// Connect again after the next backoff step.
    case backOff
    /// Stop until the next `start`.
    case hold
  }

  private func run(_ run: Int) async {
    var attempt = 0
    var refusedTokens = 0
    var halted = false
    while !Task.isCancelled {
      guard let access = try? await session.access() else { break }
      let token = access.token
      let opened = now()
      let (end, greeted) = await connect(access)
      if greeted { refusedTokens = .zero }
      let steady = now().timeIntervalSince(opened) >= Self.steadySeconds
      if steady { attempt = .zero }
      guard !Task.isCancelled else { break }
      switch await next(after: end, token: token, steady: steady, refusedTokens: &refusedTokens) {
      case .again:
        continue
      case .backOff:
        await pause(backoff(attempt))
        attempt += 1
      case .hold:
        halted = true
      }
      if halted { break }
    }
    finish(run, halted: halted)
  }

  /// The run ended: it gives up the socket unless a newer `start` owns it, and every request
  /// still waiting for a connection fails as never sent.
  private func finish(_ run: Int, halted: Bool) {
    if runs == run {
      runner = nil
      held = held || halted
    }
    for (_, waiter) in waiting { waiter.resume(throwing: URLError(.notConnectedToInternet)) }
    waiting = [:]
  }

  /// The step after `end`, as docs/api.md "Live socket" says: a refused or expired token renews
  /// once (a second refusal in a row holds), a revoked device, an app the bot will not serve, a
  /// newer socket or a flood hold, 429 waits its `Retry-After`, at most
  /// `ReadFailure.longestWaitSeconds`, anything else backs off.
  private func next(after end: LiveEnd, token: String, steady: Bool, refusedTokens: inout Int) async -> Next {
    switch end {
    case .refused(Self.unauthorized, _):
      refusedTokens += 1
      guard refusedTokens < Self.authFailureLimit else { return .hold }
      await session.rejected(token)
      return .again
    case .closed(Self.accessExpired):
      // A renewed token connects at once; a socket the bot ends this way soon after it opened
      // (the clocks disagree on the expiry) backs off, so renewals never loop.
      await session.rejected(token)
      return steady ? .again : .backOff
    case .closed(Self.revoked):
      await session.rejected(token)
      return .hold
    case .refused(Self.conflict, _), .closed(Self.appTooOld):
      Task { @MainActor in Container.shared.appUpdateGate().refused() }
      return .hold
    case .refused(Self.forbidden, _), .closed(Self.replaced), .closed(Self.tooManyFrames):
      return .hold
    case .refused(Self.tooMany, let retryAfter?):
      try? await sleep(Double(ReadFailure.capped(retryAfter)))
      return .again
    default:
      return .backOff
    }
  }

  /// One socket from its upgrade to its end, and whether the bot said hello on it.
  private func connect(_ access: BotAccess) async -> (LiveEnd, Bool) {
    let bot = access.bot ?? baseURL
    dialed = bot
    var request = URLRequest(url: bot.appendingPathComponent(Self.route))
    request.setValue("\(APIClient.bearerScheme) \(access.token)", forHTTPHeaderField: APIClient.authorizationHeader)
    APIClient.nameBuild(&request)
    let wire = dialer.open(request)
    sockets += 1
    let socket = sockets
    self.wire = wire
    hello = nil
    confirmed = []
    settling = []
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
        if greeted { notifyAll(reread: !held) }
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
}
