import FactoryTesting
import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// A live socket's wire that the test feeds frames and ends, and that records what the app sent.
final class FakeWire: LiveWire, Sendable {
  private struct State {
    var inbox: [Result<String, LiveEnd>] = []
    var waiter: CheckedContinuation<String, any Error>?
    var sent: [String] = []
  }

  let request: URLRequest
  private let state = Mutex(State())

  init(_ request: URLRequest) {
    self.request = request
  }

  var sent: [String] { state.withLock { $0.sent } }

  /// The frames the app sent, decoded as `T` where they are one.
  func sent<T: Decodable>(_ type: T.Type) -> [T] {
    sent.compactMap { try? Wire.decoder().decode(T.self, from: Data($0.utf8)) }
  }

  func push(_ next: Result<String, LiveEnd>) {
    let waiter = state.withLock { state -> CheckedContinuation<String, any Error>? in
      guard let waiter = state.waiter else {
        state.inbox.append(next)
        return nil
      }
      state.waiter = nil
      return waiter
    }
    waiter?.resume(with: next.mapError { $0 as any Error })
  }

  func send(_ text: String) async throws {
    state.withLock { $0.sent.append(text) }
  }

  func receive() async throws -> String {
    try await withCheckedThrowingContinuation { continuation in
      let next = state.withLock { state -> Result<String, LiveEnd>? in
        guard state.inbox.isEmpty else { return state.inbox.removeFirst() }
        state.waiter = continuation
        return nil
      }
      if let next { continuation.resume(with: next.mapError { $0 as any Error }) }
    }
  }

  func close() {
    push(.failure(.closed(code: LiveSocketTests.normalClose)))
  }
}

/// Opens fake wires, each started by the next of `script`.
final class FakeDialer: LiveDialer, Sendable {
  private struct State {
    var wires: [FakeWire] = []
    var script: [@Sendable (FakeWire) -> Void]
  }

  private let state: Mutex<State>

  init(_ script: [@Sendable (FakeWire) -> Void] = []) {
    state = Mutex(State(script: script))
  }

  var wires: [FakeWire] { state.withLock { $0.wires } }

  func open(_ request: URLRequest) -> any LiveWire {
    let wire = FakeWire(request)
    let start = state.withLock { state -> (@Sendable (FakeWire) -> Void)? in
      state.wires.append(wire)
      return state.script.isEmpty ? nil : state.script.removeFirst()
    }
    start?(wire)
    return wire
  }
}

/// The HTTP side: answers every request with `status` and records the paths.
final class FakeHTTP: APITransport, Sendable {
  static let status = 299
  private let paths = Mutex<[String]>([])

  var asked: [String] { paths.withLock { $0 } }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    paths.withLock { $0.append(request.url?.path ?? "") }
    guard let url = request.url,
      let response = HTTPURLResponse(url: url, statusCode: Self.status, httpVersion: nil, headerFields: nil) else {
      throw URLError(.badURL)
    }
    return (Data(), response)
  }
}

/// A condition a test waited for never held.
struct NeverHeld: Error {}

@Suite(.container) struct LiveSocketTests {
  static let normalClose = 1000
  static let base = URL(string: "https://api.tickr.test")!
  /// The silent-link test runs the socket's clock this many times faster than real time.
  static let fastClock = 1000.0
  /// How long a test waits for what the socket's tasks should do, in seconds, however busy the
  /// test machine is. A wait ends as soon as its condition holds.
  static let patience = 30
  /// How often a waiting test looks again, in milliseconds.
  static let poll = 5

  func text(_ name: String) throws -> String {
    try #require(String(bytes: try fixture(name), encoding: .utf8))
  }

  /// A device signed in with access token "a1"; each renewal answers the next pair, "a2" and on.
  func session(renewals: Int = 3) async throws -> BotSession {
    let answers = (0..<renewals).map { ScriptedTransport.Answer.http(APIClient.ok, sessionJSON("a\($0 + 2)", "r\($0 + 2)")) }
    let bot = BotSession(keychain: Keychain(items: MemoryKeychain()), transport: ScriptedTransport(answers),
      keys: MemoryKeys(), now: { Date() })
    await bot.signedIn(try signedInAnswer("a1", "r1"))
    return bot
  }

  /// A socket on real time (a beat is 5 s, so no link goes silent during a test), or on a clock
  /// `scale` times faster.
  func makeSocket(
    _ dialer: FakeDialer, session: BotSession, http: any APITransport = FakeHTTP(), scale: Double = 1
  ) -> LiveSocket {
    let started = Date()
    return LiveSocket(baseURL: Self.base, session: session, dialer: dialer, http: http,
      sleep: { try await Task.sleep(for: .seconds($0 / scale)) }, random: { 0 },
      now: { started.addingTimeInterval(Date().timeIntervalSince(started) * scale) })
  }

  /// Waits until `condition` holds; throws when it still does not after `patience` seconds.
  func until(_ condition: @Sendable () async -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(Self.patience)
    while await !condition() {
      guard ContinuousClock.now < deadline else { throw NeverHeld() }
      try await Task.sleep(for: .milliseconds(Self.poll))
    }
  }

  /// Waits until the socket's run ended (stopped, held, or never started a socket).
  func ended(_ socket: LiveSocket) async throws {
    try await until { await socket.runner == nil }
  }

  /// Waits until the socket sent its first watch frame, which follows the bot's hello.
  func watching(_ dialer: FakeDialer) async throws -> FakeWire {
    try await until { dialer.wires.first.map { !$0.sent(LiveWatchV1.self).isEmpty } ?? false }
    return try #require(dialer.wires.first)
  }

  func get(_ path: String) -> URLRequest {
    var request = URLRequest(url: Self.base.appendingPathComponent(String(path.dropFirst())))
    request.httpMethod = APIClient.get
    return request
  }

  @Test func theUpgradeCarriesTheTokenAndTheWatchesFollowTheHello() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    let wire = try await watching(dialer)
    #expect(wire.request.value(forHTTPHeaderField: APIClient.authorizationHeader) == "Bearer a1")
    #expect(wire.request.url?.path == "/live")
    #expect(wire.sent(LiveWatchV1.self).last?.watches.map(\.path) == ["/commands/pending"])
    await socket.stop()
  }

  @Test func aWatchedReadIsAnsweredFromItsDocumentAndNeverAsked() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    let changes = await socket.changes(owner: "home")
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    let wire = try await watching(dialer)
    wire.push(.success(try text("live-doc-v1.json")))
    var ticks = changes.makeAsyncIterator()
    #expect(await ticks.next() != nil)
    let (data, response) = try await socket.response(to: get("/commands/pending"))
    #expect((response as? HTTPURLResponse)?.statusCode == APIClient.ok)
    #expect(try Wire.decoder().decode(PendingCommandsV1.self, from: data).commands.map(\.kind) == [.flatten])
    #expect(wire.sent(LiveRequestV1.self).isEmpty)
    await socket.stop()
  }

  @Test func aCommandGoesAsARequestWithItsKeyAndTakesItsReply() async throws {
    let hello = try text("live-hello-v1.json")
    let reply = try text("live-reply-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    let client = APIClient(baseURL: Self.base, transport: socket)
    let sent = Task { try await client.send(.flattenSymbol("ABCD"), idempotencyKey: "press-1") }
    try await until { dialer.wires.first.map { !$0.sent(LiveRequestV1.self).isEmpty } ?? false }
    let wire = try #require(dialer.wires.first)
    let request = try #require(wire.sent(LiveRequestV1.self).first)
    #expect(request.method == .post)
    #expect(request.path == "/commands/flatten")
    #expect(request.key == "press-1")
    #expect(request.body == .object(["symbol": .string("ABCD")]))
    wire.push(.success(reply.replacingOccurrences(of: "\"r-41\"", with: "\"\(request.id)\"")))
    #expect(try await sent.value.command.kind == .flatten)
    await socket.stop()
  }

  @Test func aCommandWhoseSocketDropsIsNeverSentAgain() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }, { $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    let client = APIClient(baseURL: Self.base, transport: socket)
    let sent = Task { try await client.send(.flatten, idempotencyKey: "press-2") }
    try await until { dialer.wires.first.map { !$0.sent(LiveRequestV1.self).isEmpty } ?? false }
    try #require(dialer.wires.first).push(.failure(.lost))
    await #expect(throws: APIError.self) { try await sent.value }
    try await until { dialer.wires.count == 2 }
    try await until { await socket.isOpen }
    #expect(dialer.wires.last?.sent(LiveRequestV1.self).isEmpty == true)
    await socket.stop()
  }

  @Test func theSignInRoutesStayHTTP() async throws {
    let http = FakeHTTP()
    let dialer = FakeDialer()
    let socket = makeSocket(dialer, session: try await session(), http: http)
    var refresh = get(APIClient.refreshPath)
    refresh.httpMethod = APIClient.post
    var signOut = get(APIClient.sessionPath)
    signOut.httpMethod = APIClient.delete
    _ = try await socket.response(to: refresh)
    _ = try await socket.response(to: signOut)
    _ = try await socket.response(to: get(APIClient.appSupportPath))
    _ = try await socket.response(to: get(APIClient.liveActivityPath))
    #expect(http.asked == [APIClient.refreshPath, APIClient.sessionPath, APIClient.appSupportPath,
      APIClient.liveActivityPath])
    #expect(dialer.wires.isEmpty)
  }

  @Test func noUpgradeGoesOutWithoutAToken() async throws {
    let dialer = FakeDialer()
    let signedOut = BotSession(keychain: Keychain(items: MemoryKeychain()), transport: FakeHTTP(),
      keys: MemoryKeys(), now: { Date() })
    let socket = makeSocket(dialer, session: signedOut)
    await socket.start()
    try await ended(socket)
    #expect(dialer.wires.isEmpty)
    await #expect(throws: UnsentRequest.self) { try await socket.answerOnce(to: get("/status")) }
    #expect(dialer.wires.isEmpty)
  }

  @Test func twoRefusedTokensHoldTheSocketUntilTheNextStart() async throws {
    let refused: @Sendable (FakeWire) -> Void = { $0.push(.failure(.refused(status: LiveSocket.unauthorized, retryAfter: nil))) }
    let dialer = FakeDialer([refused, refused, refused])
    let socket = makeSocket(dialer, session: try await session())
    await socket.start()
    try await until { dialer.wires.count == LiveSocket.authFailureLimit }
    try await ended(socket)
    await #expect(throws: UnsentRequest.self) { try await socket.answerOnce(to: get("/status")) }
    #expect(await socket.runner == nil)
    #expect(dialer.wires.count == LiveSocket.authFailureLimit)
  }

  @Test func aRefusedUpgradeNeverWaitsLongerThanTheConnectionCard() async throws {
    let slept = Mutex<[Double]>([])
    let dialer = FakeDialer([
      { $0.push(.failure(.refused(status: LiveSocket.tooMany, retryAfter: 86_400))) },
      { $0.push(.failure(.closed(code: LiveSocket.replaced))) },
    ])
    let socket = LiveSocket(baseURL: Self.base, session: try await session(), dialer: dialer, http: FakeHTTP(),
      sleep: { seconds in slept.withLock { $0.append(seconds) } }, random: { 0 })
    await socket.start()
    try await ended(socket)
    #expect(slept.withLock { $0.contains(Double(ReadFailure.longestWaitSeconds)) })
    #expect(slept.withLock { $0.allSatisfy { $0 <= Double(ReadFailure.longestWaitSeconds) } })
    #expect(dialer.wires.count == 2)
  }

  @Test func anAccessThatExpiresAtOnceAndALostLinkReconnectAfterABackoff() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([
      { $0.push(.success(hello)); $0.push(.failure(.closed(code: LiveSocket.accessExpired))) },
      { $0.push(.success(hello)); $0.push(.failure(.lost)) },
      { $0.push(.success(hello)) },
    ])
    let socket = makeSocket(dialer, session: try await session())
    await socket.start()
    try await until { dialer.wires.count == 3 }
    try await until { await socket.isOpen }
    await socket.stop()
  }

  @Test(arguments: [LiveSocket.replaced, LiveSocket.tooManyFrames])
  func aCloseThatSaysStopIsNotRetried(code: Int) async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)); $0.push(.failure(.closed(code: code))) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.start()
    try await ended(socket)
    #expect(dialer.wires.count == 1)
    #expect(await !socket.isOpen)
  }

  @Test func aSilentLinkIsClosedAndOpenedAgain() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }, { $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session(), scale: Self.fastClock)
    await socket.start()
    try await until { dialer.wires.count >= 2 }
    await socket.stop()
  }

  @Test func aStoppedSocketStaysClosed() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.start()
    try await until { await socket.isOpen }
    await socket.stop()
    await socket.watch(owner: "home", [.init(name: "status", path: "/status")])
    #expect(await socket.runner == nil)
    #expect(dialer.wires.count == 1)
  }

  @Test func aWatchedReadWaitsForItsFirstDocumentInsteadOfAsking() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    let read = Task { try await socket.response(to: get("/commands/pending")) }
    let wire = try await watching(dialer)
    wire.push(.success(try text("live-doc-v1.json")))
    let (_, response) = try await read.value
    #expect((response as? HTTPURLResponse)?.statusCode == APIClient.ok)
    #expect(wire.sent(LiveRequestV1.self).isEmpty)
    await socket.stop()
  }

  @Test func aDroppedSocketTellsEveryOwnerToReadAgainAndNoDocumentAnswers() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    let changes = await socket.changes(owner: "home")
    var ticks = changes.makeAsyncIterator()
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    let wire = try await watching(dialer)
    wire.push(.success(try text("live-doc-v1.json")))
    _ = await ticks.next()
    wire.push(.failure(.closed(code: LiveSocket.replaced)))
    #expect(await ticks.next() != nil)
    try await ended(socket)
    await #expect(throws: UnsentRequest.self) { try await socket.answerOnce(to: get("/commands/pending")) }
  }

  @Test func aPullAsksTheBotForOnlyThatScreensDocumentsAgain() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    await socket.watch(owner: "other", [.init(name: "status", path: "/status")])
    let wire = try await watching(dialer)
    try await until { wire.sent(LiveWatchV1.self).last?.watches.count == 2 }
    wire.push(.success(try text("live-doc-v1.json")))
    try await until { await socket.builtAt("pending") != nil }
    let before = wire.sent(LiveWatchV1.self).count
    await socket.refresh(["home"])
    try await until { wire.sent(LiveWatchV1.self).count >= before + 2 }
    let frames = wire.sent(LiveWatchV1.self).dropFirst(before)
    #expect(frames.map { $0.watches.map(\.watch) } == [["status"], ["pending", "status"]])
    #expect(frames.last?.watches.allSatisfy { $0.have == nil } == true)
    let read = Task { try await socket.response(to: get("/commands/pending")) }
    try await until { await socket.awaitingDoc["pending"]?.isEmpty == false }
    wire.push(.success(try text("live-doc-v1.json")))
    #expect((try await read.value.1 as? HTTPURLResponse)?.statusCode == APIClient.ok)
    #expect(wire.sent(LiveRequestV1.self).isEmpty)
    await socket.stop()
  }
}
