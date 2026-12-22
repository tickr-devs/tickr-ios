import Foundation
import Testing
@testable import TickrKit

/// Patches (docs/api.md "Live socket"): what a change does to a document, and the socket holding
/// the patched document as the bot's current answer.
@Suite struct LiveChangeTests {
  func json(_ text: String) throws -> JSONValue { try Wire.decoder().decode(JSONValue.self, from: Data(text.utf8)) }

  func applied(_ change: String, to old: String) throws -> JSONValue {
    try Wire.decoder().decode(LiveChange.self, from: Data(change.utf8)).applied(to: json(old))
  }

  @Test(arguments: [
    (#"{"a":1,"b":[1]}"#, #"{"keys":{"b":{"items":[]},"c":{"set":null}},"gone":["a"]}"#, #"{"b":[],"c":null}"#),
    (#"[1,2,3,4]"#, #"{"items":[[2,2],{"add":[null,{"n":5}]},[0,1]]}"#, #"[3,4,null,{"n":5},1]"#),
    (
      #"[{"s":"A","p":"1"},{"s":"B","p":"1"}]"#, #"{"items":[[1,{"keys":{"p":{"set":"2"}}}],[0,1]]}"#,
      #"[{"s":"B","p":"2"},{"s":"A","p":"1"}]"#
    ),
    (#"{"a":{"b":true}}"#, #"{"set":[1]}"#, "[1]"),
  ])
  func aChangeGivesTheNewDocument(old: String, change: String, new: String) throws {
    #expect(try applied(change, to: old) == json(new))
  }

  @Test(arguments: [
    ("[1]", #"{"items":[[0,2]]}"#), ("[1]", #"{"items":[[-1,1]]}"#), ("[1]", #"{"items":[[1,{"set":2}]]}"#),
    ("[1]", #"{"keys":{}}"#), (#"{"a":1}"#, #"{"items":[]}"#),
    ("{}", #"{"keys":{"a":{"items":[]}}}"#),
  ])
  func aChangeOfAnotherDocumentIsRefused(old: String, change: String) {
    #expect(throws: LiveChange.Misfit.self) { try applied(change, to: old) }
  }

  @Test func aWatchFrameNamesPatchesOnlyWhenAskedFor() throws {
    func keys(_ patches: Bool) throws -> [String] {
      let data = try Wire.encoder().encode(LiveWatchV1(id: "w-1", watches: [], patches: patches))
      return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any]).keys.sorted()
    }
    #expect(try keys(true) == ["id", "patches", "type", "watches"])
    #expect(try keys(false) == ["id", "type", "watches"])
  }
}

extension LiveSocketTests {
  /// A socket watching the pending commands that holds the document of the fixture, and its wire.
  func holding(_ hello: String) async throws -> (LiveSocket, FakeWire) {
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let socket = makeSocket(dialer, session: try await session())
    await socket.watch(owner: "home", [.init(name: "pending", path: "/commands/pending")])
    let wire = try await watching(dialer)
    wire.push(.success(try text("live-doc-v1.json")))
    try await until { await socket.builtAt("pending") != nil }
    return (socket, wire)
  }

  @Test func aPatchChangesTheHeldDocument() async throws {
    let (socket, wire) = try await holding(try text("live-hello-v1.json"))
    #expect(wire.sent(LiveWatchV1.self).last?.patches == true)
    let patch = try Wire.decoder().decode(LivePatchV1.self, from: fixture("live-patch-v1.json"))
    wire.push(.success(try text("live-patch-v1.json")))
    try await until { await socket.builtAt("pending") == patch.builtAt.date }
    #expect(try commands(try await socket.response(to: get("/commands/pending"))) == 2)
    let held = await socket.docs["pending"]?.doc.sha256
    #expect(held == patch.sha256)
    #expect(wire.sent(LiveRequestV1.self).isEmpty)
    await socket.stop()
  }

  @Test func aPatchOfADocumentNotHeldAsksForTheWholeOne() async throws {
    let (socket, wire) = try await holding(try text("live-hello-v1.json"))
    let before = wire.sent(LiveWatchV1.self).count
    let sha256 = await socket.docs["pending"]?.doc.sha256
    let held = try #require(sha256)
    wire.push(.success(try text("live-patch-v1.json").replacingOccurrences(of: held, with: "another")))
    try await until { wire.sent(LiveWatchV1.self).count == before + 2 }
    let frames = wire.sent(LiveWatchV1.self).suffix(2)
    #expect(frames.first?.watches.isEmpty == true)
    #expect(frames.last?.watches.map(\.watch) == ["pending"] && frames.last?.watches.first?.have == nil)
    // A read waits for the whole document instead of showing the one held.
    let read = Task { try await socket.response(to: get("/commands/pending")) }
    try await until { await socket.awaitingDoc["pending"]?.isEmpty == false }
    wire.push(.success(try pendingDoc(rev: 1, empty: true)))
    #expect(try commands(try await read.value) == .zero)
    await socket.stop()
  }

  @Test func aBotWithoutPatchesIsNotAskedForThem() async throws {
    var hello = try #require(try JSONSerialization.jsonObject(with: try fixture("live-hello-v1.json")) as? [String: Any])
    hello["patches"] = nil
    let (socket, wire) = try await holding(
      try #require(String(bytes: try JSONSerialization.data(withJSONObject: hello), encoding: .utf8)))
    #expect(wire.sent.allSatisfy { !$0.contains("patches") })
    await socket.stop()
  }
}
