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

  @Test(arguments: [
    #"{"moved":[0,1]}"#, #"{"items":[{"moved":1}]}"#, "[]", "{}", #"{"gone":["a"]}"#,
    #"{"keys":{},"items":[]}"#, #"{"keys":{},"moved":[0,1]}"#, #"{"set":1,"keys":{}}"#,
    #"{"items":[],"moved":[0,1]}"#, #"{"set":1,"other":2}"#, #"{"keys":{"a":{"set":1,"other":2}}}"#,
    #"{"items":[[0]]}"#, #"{"items":[[0,2,1]]}"#, #"{"items":[[0,{"set":1},2]]}"#, #"{"items":[{"add":[],"at":3}]}"#,
  ])
  func aChangeInAnUnknownFormKeepsItsPatchReadable(change: String) throws {
    var frame = try #require(try JSONSerialization.jsonObject(with: try fixture("live-patch-v1.json")) as? [String: Any])
    frame["change"] = try JSONSerialization.jsonObject(with: Data(change.utf8))
    let patch = try Wire.decoder().decode(LivePatchV1.self, from: try JSONSerialization.data(withJSONObject: frame))
    #expect(patch.watch == "pending" && patch.change == .unreadable)
    #expect(throws: LiveChange.Misfit.self) { try patch.change.applied(to: .null) }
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
    let docs = await socket.docs
    #expect(docs["pending"]?.doc.sha256 == patch.sha256)
    #expect(wire.sent(LiveRequestV1.self).isEmpty)
    await socket.stop()
  }

  /// The fixture's patch with another `base` or `change`.
  func patch(_ key: String, _ value: String) throws -> String {
    var frame = try #require(try JSONSerialization.jsonObject(with: try fixture("live-patch-v1.json")) as? [String: Any])
    frame[key] = try JSONSerialization.jsonObject(with: Data(value.utf8), options: .fragmentsAllowed)
    return try #require(String(bytes: try JSONSerialization.data(withJSONObject: frame), encoding: .utf8))
  }

  @Test(arguments: [
    ("base", #""another document""#),
    ("change", #"{"keys":{"commands":{"keys":{}}}}"#),
    ("change", #"{"moved":[0,1]}"#),
    ("change", #"{"keys":{"commands":{"items":[{"moved":1}]}}}"#),
    ("change", #"{"keys":{"commands":{"set":[]}},"moved":[0,1]}"#),
  ])
  func aPatchThatDoesNotApplyAsksForTheWholeDocument(key: String, value: String) async throws {
    let (socket, wire) = try await holding(try text("live-hello-v1.json"))
    let before = wire.sent(LiveWatchV1.self).count
    let refused = try patch(key, value)
    wire.push(.success(refused))
    wire.push(.success(refused)) // one more in flight asks nothing more
    try await until { wire.sent(LiveWatchV1.self).count >= before + 2 }
    let read = Task { try await socket.response(to: get("/commands/pending")) }
    try await until { await socket.awaitingDoc["pending"]?.isEmpty == false }
    let frames = wire.sent(LiveWatchV1.self).dropFirst(before)
    #expect(frames.map { $0.watches.map(\.watch) } == [[], ["pending"]])
    let asked = try #require(frames.last)
    #expect(asked.watches.first?.have == nil)
    // A beat sent before the bot read those frames still names the watch; the read waits on.
    wire.push(.success(try text("live-beat-v1.json").replacingOccurrences(of: "\"status\"", with: "\"pending\"")))
    wire.push(.success(try text("live-reply-v1.json").replacingOccurrences(of: "\"r-41\"", with: "\"\(asked.id)\"")))
    wire.push(.success(try pendingDoc(rev: 1, empty: true)))
    #expect(try commands(try await read.value) == .zero)
    #expect(wire.sent(LiveRequestV1.self).isEmpty)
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
