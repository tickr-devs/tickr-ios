import Foundation
import Testing
@testable import TickrKit

@Suite("A position the bot is selling is no missing-stop alarm")
struct CloseCoverTests {
  @Test func aSellingCloseCoversItsMissingStop() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-selling.json"))
    let status = try #require(response.status)
    let position = try #require(status.positions.first)
    #expect(position.stop.state == .missing)
    #expect(status.isClosing("ABCD"))
    #expect(status.isCovered(position))
    #expect(status.coverState(position) == .pending)
    let headline = Headline.make(response: response, readFailed: false)
    #expect(headline.severity == .attention)
    #expect(headline.text == String(localized: L10n.headlineClosing("ABCD")))
    // The ticker's stop event says the close, amber, not a red missing stop.
    let open = String(localized: L10n.tagOpen)
    let stop = try #require(Board.events(status).first { $0.text.hasPrefix("ABCD ") && $0.tag != open })
    #expect(stop.tone == .amber)
    #expect(stop.tag == String(localized: CloseStepText.closing))
  }

  @Test func aFenceThatMayHoldTheCloseKeepsTheAlarm() throws {
    // The sample's foreign-position fence is the operator's own: the close still counts.
    // A cancel the broker never confirmed may hold the close: then it does not.
    let data = try fixture("status-response-v1.close-selling.json")
    var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    var fences = try #require(status["fences"] as? [[String: Any]])
    fences[0]["kind"] = "cancel-unknown:ABCD-s1"
    status["fences"] = fences
    json["status"] = status
    let held = try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
    #expect(held.status?.isClosing("ABCD") == false)
  }

  @Test func aStuckCloseIsNotClosing() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-refused.json"))
    let status = try #require(response.status)
    #expect(!status.isClosing("ABCD"))
    let position = try #require(status.positions.first)
    #expect(status.coverState(position) == position.stop.state)
  }

  /// The bot's own stop after the broker refused the stops of several trades: buying waits for
  /// Resume, a close goes on.
  @Test func refusedStopsHoldEntriesNotCloses() throws {
    let data = try fixture("status-response-v1.close-selling.json")
    var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    var fences = try #require(status["fences"] as? [[String: Any]])
    fences[0]["kind"] = "stops-refused"
    status["fences"] = fences
    let params = ["fence": "stops_refused", "broker": "Some Broker", "trades": "3"]
    status["entry_block"] = ["cause": "stops_refused", "text": "bot words", "attention": true, "params": params]
      as [String: Any]
    json["status"] = status
    let held = try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
    let read = try #require(held.status)
    #expect(read.isClosing("ABCD"))
    #expect(read.entriesHold == .stopsRefused)
    let line = try #require(FenceReason.stopsRefused.text(params))
    #expect(line.contains("Some Broker") && line.contains("3"))
    #expect(read.resumeLine == line)
    #expect(try ApiText.entryBlock(#require(read.entryBlock)) == line)
    // Without its values the fence's name shows.
    #expect(ApiText.entryBlock(EntryBlock(cause: "stops_refused", text: "bot words", attention: true))
      == String(localized: L10n.fenceStopsRefused))
  }
}
