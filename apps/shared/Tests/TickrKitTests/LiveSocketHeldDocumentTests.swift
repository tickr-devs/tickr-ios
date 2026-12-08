import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// A document kept from an earlier socket answers no read until the bot sends it again or names
/// it fresh, so a screen back from the background never shows the state it left with as current.
extension LiveSocketTests {
  /// The pending document of the fixture at revision `rev`, with no command in it when `empty`.
  /// The bot counts revisions per watch per socket: a new socket starts again at 1.
  func pendingDoc(rev: Int, empty: Bool) throws -> String {
    var doc = try #require(try JSONSerialization.jsonObject(with: try fixture("live-doc-v1.json")) as? [String: Any])
    var body = try #require(doc["body"] as? [String: Any])
    if empty { body["commands"] = [Any]() }
    doc["body"] = body
    doc["rev"] = rev
    return try #require(String(bytes: try JSONSerialization.data(withJSONObject: doc), encoding: .utf8))
  }

  static let heldRev = 5

  func commands(_ answer: (Data, URLResponse)) throws -> Int {
    try Wire.decoder().decode(PendingCommandsV1.self, from: answer.0).commands.count
  }

  /// A socket that held the pending document, then was stopped and started again.
  func restarted(_ dialer: FakeDialer) async throws -> LiveSocket {
    let socket = makeSocket(dialer, session: try await session())
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    try await watching(dialer).push(.success(try pendingDoc(rev: Self.heldRev, empty: false)))
    try await until { await socket.builtAt("pending") != nil }
    await socket.stop()
    await socket.start()
    try await until { dialer.wires.count == 2 }
    return socket
  }

  @Test func aDocumentFromTheLastSocketWaitsForTheBotsNewOne() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }, { $0.push(.success(hello)) }])
    let socket = try await restarted(dialer)
    let read = Task { try await socket.response(to: get("/commands/pending")) }
    try await until { await socket.awaitingDoc["pending"]?.isEmpty == false }
    let wire = try #require(dialer.wires.last)
    wire.push(.success(try pendingDoc(rev: 1, empty: true)))
    #expect(try commands(try await read.value) == .zero)
    #expect(wire.sent(LiveRequestV1.self).isEmpty)
    await socket.stop()
  }

  @Test func aDocumentTheBotNamesFreshAnswersAgain() async throws {
    let hello = try text("live-hello-v1.json")
    let beat = try text("live-beat-v1.json").replacingOccurrences(of: "\"status\"", with: "\"pending\"")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }, { $0.push(.success(hello)) }])
    let socket = try await restarted(dialer)
    let read = Task { try await socket.response(to: get("/commands/pending")) }
    try await until { await socket.awaitingDoc["pending"]?.isEmpty == false }
    let wire = try #require(dialer.wires.last)
    wire.push(.success(beat))
    let (data, _) = try await read.value
    #expect(try Wire.decoder().decode(PendingCommandsV1.self, from: data).commands.map(\.kind) == [.flatten])
    #expect(wire.sent(LiveRequestV1.self).isEmpty)
    await socket.stop()
  }

  @Test func aStoppedSocketAsksNoOwnerToReadWhileItIsAway() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    let changes = await socket.changes(owner: "home")
    let ticks = Mutex(0)
    let counting = Task { for await _ in changes { ticks.withLock { $0 += 1 } } }
    defer { counting.cancel() }
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    try await watching(dialer).push(.success(try text("live-doc-v1.json")))
    try await until { ticks.withLock { $0 } == 1 }
    await socket.stop()
    try await until { await !socket.isOpen }
    try await Task.sleep(for: .milliseconds(Self.poll * Self.poll))
    #expect(ticks.withLock { $0 } == 1)
  }

  @Test func aPulledDocumentStartingItsCountAgainReplacesTheHeldOne() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    let wire = try await watching(dialer)
    wire.push(.success(try pendingDoc(rev: Self.heldRev, empty: false)))
    try await until { await socket.builtAt("pending") != nil }
    await socket.refresh(["home"])
    let read = Task { try await socket.response(to: get("/commands/pending")) }
    try await until { await socket.awaitingDoc["pending"]?.isEmpty == false }
    wire.push(.success(try pendingDoc(rev: 1, empty: true)))
    #expect(try commands(try await read.value) == .zero)
    await socket.stop()
  }

  @Test func anotherDaysDocumentNeverAnswersTheNewDay() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending?day=1")])
    let wire = try await watching(dialer)
    wire.push(.success(try pendingDoc(rev: Self.heldRev, empty: false)))
    try await until { await socket.builtAt("pending") != nil }
    let sentBefore = wire.sent(LiveWatchV1.self).count
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending?day=2")])
    #expect(await socket.builtAt("pending") == nil)
    var request = URLRequest(url: try #require(URL(string: Self.base.absoluteString + "/commands/pending?day=2")))
    request.httpMethod = APIClient.get
    let read = Task { [request] in try await socket.response(to: request) }
    try await until { await socket.awaitingDoc["pending"]?.isEmpty == false }
    try await until { wire.sent(LiveWatchV1.self).count > sentBefore }
    // Still the old day's: built before the bot read the new watch frame.
    wire.push(.success(try pendingDoc(rev: Self.heldRev + 1, empty: false)))
    let frame = try #require(wire.sent(LiveWatchV1.self).last)
    wire.push(.success(try text("live-reply-v1.json").replacingOccurrences(of: "\"r-41\"", with: "\"\(frame.id)\"")))
    wire.push(.success(try pendingDoc(rev: 1, empty: true)))
    #expect(try commands(try await read.value) == .zero)
    await socket.stop()
  }

  @Test func aReadAskedBeforeTheAppStartsTheSocketAgainWaitsForIt() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }, { $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    try await watching(dialer).push(.success(try pendingDoc(rev: Self.heldRev, empty: false)))
    try await until { await socket.builtAt("pending") != nil }
    await socket.stop()
    try await until { await !socket.isOpen }
    let read = Task { try await socket.response(to: get("/commands/pending")) }
    try await until { await socket.waiting.isEmpty == false }
    await socket.start()
    try await until { dialer.wires.count == 2 }
    try await until { await socket.awaitingDoc["pending"]?.isEmpty == false }
    try #require(dialer.wires.last).push(.success(try pendingDoc(rev: 1, empty: true)))
    #expect(try commands(try await read.value) == .zero)
    await socket.stop()
  }

  @Test func aReadWhoseSocketIsFoundDeadAsksOnceMoreOnTheNext() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }, { $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    let first = try await watching(dialer)
    let read = Task { try await socket.response(to: get("/commands/pending")) }
    try await until { await socket.awaitingDoc["pending"]?.isEmpty == false }
    first.push(.failure(.lost))
    try await until { dialer.wires.count == 2 }
    try await until { await socket.awaitingDoc["pending"]?.isEmpty == false }
    try #require(dialer.wires.last).push(.success(try pendingDoc(rev: 1, empty: true)))
    #expect(try commands(try await read.value) == .zero)
    await socket.stop()
  }

  @Test func aLateBackgroundChangeNeverStopsTheSocketInFront() async throws {
    let hello = try text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.scene(active: true, step: 2)
    await socket.scene(active: false, step: 1)
    try await until { await socket.isOpen }
    #expect(await socket.runner != nil)
    await socket.stop()
  }
}
