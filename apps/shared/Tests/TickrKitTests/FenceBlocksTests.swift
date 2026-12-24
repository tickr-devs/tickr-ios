import Foundation
import Testing
@testable import TickrKit

@Suite struct FenceBlocksTests {
  @Test("The operator's pause is an event of its own, never a block of the bot's")
  func pauseIsNoBlock() throws {
    var object = try #require(JSONSerialization.jsonObject(with: fixture("status-response-v1.json")) as? [String: Any])
    var body = try #require(object["status"] as? [String: Any])
    let since = "2026-11-16T15:00:00.123Z"
    body["fences"] = ["entry-stop", "watchdog-started"].map { ["kind": $0, "since": since, "text": "t"] }
    object["status"] = body
    let response = try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: object))
    let status = try #require(response.status)
    let tags = Dictionary(uniqueKeysWithValues: Board.events(status).map { ($0.id, $0.tag) })
    #expect(tags[Board.fenceID + "entry-stop"] == String(localized: L10n.tagPaused))
    #expect(tags[Board.fenceID + "watchdog-started"] == String(localized: L10n.tagFence))
    #expect(status.fences.blocks.map(\.kind) == ["watchdog-started"])
  }
}
