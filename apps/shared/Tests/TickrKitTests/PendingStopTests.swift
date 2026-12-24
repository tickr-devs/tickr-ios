import Foundation
import Testing
@testable import TickrKit

/// The headline of a position whose stop the broker still has to confirm.
@Suite struct PendingStopTests {
  /// The sample status, its position's stop in `stop`, with these fences and no entry block.
  private static func severity(_ stop: String, fences: [String], state: String = "running") throws -> Severity {
    var json = try #require(JSONSerialization.jsonObject(with: fixture("status-response-v1.json")) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    var positions = try #require(status["positions"] as? [[String: Any]])
    let held = try #require(positions[0]["stop"] as? [String: Any])
    positions[0]["stop"] = held.merging(["state": stop]) { $1 }
    status["positions"] = positions
    status["bot_state"] = state
    status["entry_block"] = NSNull()
    status["fences"] = fences.map {
      ["kind": $0, "since": "2026-11-20T14:31:00.000Z", "text": "", "code": "", "params": [String: String]()]
    }
    json["status"] = status
    let response = try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
    let severity = Headline.make(response: response, readFailed: false).severity
    // The position's own card follows the same rule as the headline.
    let read = try #require(response.status)
    let position = try #require(read.positions.first)
    #expect(read.awaitsItsStop(position) == (severity == .attention))
    // So does the stop's event in the journal.
    let event = try #require(Board.events(read).first { $0.tag == Board.stopTag(position.stop.state) })
    #expect(event.tone == (severity == .attention ? .amber : .red))
    return severity
  }

  @Test("Every entry waits a moment for its stop: amber")
  func waiting() throws {
    #expect(try Self.severity("pending", fences: []) == .attention)
    #expect(try Self.severity("pending", fences: ["unprotected:trade-1"]) == .attention)
  }

  @Test("Past the bot's limit, or once a stop was refused, the wait is an alarm",
    arguments: ["unprotected-timeout:trade-1", "stop-rejected:trade-1", "stops-refused"])
  func failed(fence: String) throws {
    #expect(try Self.severity("pending", fences: ["unprotected:trade-1", fence]) == .alarm)
  }

  @Test("Nobody follows the stop of a stopped bot: an alarm")
  func stopped() throws {
    #expect(try Self.severity("pending", fences: [], state: "stopped") == .alarm)
  }

  @Test("A stop that is missing or cannot be read is an alarm at once", arguments: ["missing", "unknown"])
  func noStop(state: String) throws {
    #expect(try Self.severity(state, fences: ["unprotected:trade-1"]) == .alarm)
  }

  @Test("Two positions without a stop are both named, more are counted, one waiting for the broker is neither", arguments: [
    (["missing"], "Position AAAA has no verified stop (missing)."),
    (["missing", "unknown"], "Positions AAAA and BBBB have no verified stop."),
    (["missing", "pending", "missing"], "Positions AAAA and CCCC have no verified stop."),
    (["missing", "missing", "unknown"], "3 positions have no verified stop."),
  ])
  func everyMissingStopIsSaid(states: [String], text: String) throws {
    let stops = zip(["AAAA", "BBBB", "CCCC"], states).map { ($0, $1) } + [("WXYZ", "verified")]
    let headline = Headline.make(response: try BoardTests.response(stops: stops), readFailed: false)
    #expect(headline.text == text)
    #expect(headline.severity == .alarm)
  }
}
