import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// A document kept from an earlier socket answers no read until the bot sends it again or names
/// it fresh, so a screen back from the background never shows the state it left with as current.
extension LiveSocketTests {
  /// The pending document of the fixture with no command in it.
  func emptyPendingDoc() throws -> String {
    var doc = try #require(try JSONSerialization.jsonObject(with: try fixture("live-doc-v1.json")) as? [String: Any])
    var body = try #require(doc["body"] as? [String: Any])
    body["commands"] = [Any]()
    doc["body"] = body
    return try #require(String(bytes: try JSONSerialization.data(withJSONObject: doc), encoding: .utf8))
  }

  /// A socket that held the pending document, then was stopped and started again.
  func restarted(_ dialer: FakeDialer) async throws -> LiveSocket {
    let socket = makeSocket(dialer, session: try await session())
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    try await watching(dialer).push(.success(try text("live-doc-v1.json")))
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
    wire.push(.success(try emptyPendingDoc()))
    let (data, _) = try await read.value
    #expect(try Wire.decoder().decode(PendingCommandsV1.self, from: data).commands.isEmpty)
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
}
