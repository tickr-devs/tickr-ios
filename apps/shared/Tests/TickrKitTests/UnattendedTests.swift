import Foundation
import Testing
@testable import TickrKit

/// The iPhone's headline of a bot that is down and the panel under it (board PUnattended).
@Suite struct UnattendedTests {
  /// The stopped-with-a-position fixture with its state, staleness and positions changed.
  private static func response(
    state: String = "stopped", stale: Bool = true, positions: Int = 1, entries: Bool = false
  ) throws -> StatusResponseV1 {
    var json = try #require(JSONSerialization.jsonObject(
      with: fixture("status-response-v1.stopped-left-open.json")) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    let open = try #require((status["positions"] as? [[String: Any]])?.first)
    status["bot_state"] = state
    status["positions"] = (0..<positions).map { index in
      open.merging(["symbol": index == 0 ? "ABCD" : "EFGH"]) { $1 }
    }
    if positions == 0 { status["position"] = NSNull() }
    if entries {
      let working = try #require(JSONSerialization.jsonObject(
        with: fixture("status-response-v1.working-entry.json")) as? [String: Any])
      status["working_entries"] = (working["status"] as? [String: Any])?["working_entries"]
    }
    json["status"] = status
    json["stale"] = stale
    return try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
  }

  /// A minute after `response`'s last status.
  private static func soon(_ response: StatusResponseV1) throws -> Date {
    try #require(response.status).writtenAt.date.addingTimeInterval(60)
  }

  private static func since(_ response: StatusResponseV1) throws -> String {
    let since = try #require(response.status).downSince
    return "Since \(ClockText.minutes(since)) ET"
  }

  @Test("Prices stand with a stopped or silent bot, whether or not a position is open", arguments: [0, 1])
  func pricesStand(positions: Int) throws {
    #expect(try Self.response(stale: false, positions: positions).pricesStand)
    #expect(try Self.response(state: "running", positions: positions).pricesStand)
    #expect(try !Self.response(state: "running", stale: false, positions: positions).pricesStand)
  }

  @Test("Stopped with a position: amber, since when and how many, however old the status is", arguments: [false, true])
  func stopped(stale: Bool) throws {
    let response = try Self.response(stale: stale)
    let headline = try #require(Headline.botDown(response: response, run: nil, now: Self.soon(response)))
    #expect(headline.text == "Bot stopped")
    #expect(headline.severity == .attention)
    #expect(try headline.detail == "\(Self.since(response)) · 1 position open")
    #expect(headline.saysEntryBlock)
    #expect(EntryGate.make(response.status, headline: headline) == nil, "no gate beside it")
  }

  @Test("Silent with positions: red, since the last status")
  func silent() throws {
    let response = try Self.response(state: "running", positions: 2)
    let headline = try #require(Headline.botDown(response: response, run: nil, now: Self.soon(response)))
    #expect(headline.text == "Bot isn’t answering")
    #expect(headline.severity == .alarm)
    #expect(try headline.detail == "\(Self.since(response)) · 2 positions open")
  }

  @Test("A state this app does not know: red, without a time or an entry block")
  func unknown() throws {
    let response = try Self.response(state: "hibernating", stale: false)
    let headline = try #require(Headline.botDown(response: response, run: nil, now: Self.soon(response)))
    #expect(headline.text == "Bot in an unknown state")
    #expect(headline.severity == .alarm)
    #expect(headline.detail == "1 position open")
    #expect(!headline.saysEntryBlock)
  }

  @Test("A running bot with a fresh status is not down")
  func running() throws {
    let response = try Self.response(state: "running", stale: false)
    #expect(Unattended.make(response) == nil)
    let now = try Self.soon(response)
    #expect(Headline.botDown(response: response, run: nil, now: now) == nil)
    #expect(StoppedPositions.make(unattended: response) == nil)
  }

  @Test("Down since an earlier day: the day is named")
  func earlierDay() throws {
    let response = try Self.response()
    let written = try #require(response.status).downSince
    let later = written.addingTimeInterval(2 * 24 * 60 * 60)
    let headline = try #require(Headline.botDown(response: response, run: nil, now: later))
    #expect(headline.detail
      == "Since \(WireDate.dayText(written)) at \(ClockText.minutes(written)) ET · 1 position open")
  }

  @Test("Stopped today with nothing open: amber; its working entry orders are said")
  func stoppedFlat() throws {
    let flat = try Self.response(positions: 0)
    let headline = try #require(Headline.botDown(response: flat, run: .silent(start: nil), now: Self.soon(flat)))
    #expect(headline.severity == .attention)
    #expect(try headline.detail == "\(Self.since(flat)) · no open position")
    let entries = try Self.response(positions: 0, entries: true)
    let working = try #require(Headline.botDown(response: entries, run: nil, now: Self.soon(entries)))
    #expect(try working.detail == "\(Self.since(entries)) · 1 entry order working")
  }

  @Test("Flat: the schedule's rest, a silence, and a stop of an earlier day are the run's to say")
  func flatLeftToTheRun() throws {
    let flat = try Self.response(positions: 0)
    let now = try Self.soon(flat)
    let off = BotRun.off(start: now.addingTimeInterval(60 * 60), end: now.addingTimeInterval(2 * 60 * 60), weekend: false)
    #expect(Headline.botDown(response: flat, run: off, now: now) == nil)
    #expect(Headline.botDown(response: flat, run: .silent(start: nil), now: now.addingTimeInterval(24 * 60 * 60)) == nil)
    let silent = try Self.response(state: "running", positions: 0)
    #expect(Headline.botDown(response: silent, run: .silent(start: nil), now: now) == nil)
    #expect(BotRun.silent(start: nil).headline(lastAnswer: now, now: now)?.botDown == true)
  }

  @Test("The panel says why nobody watches, and offers a start only where it helps")
  func panel() throws {
    let stopped = try #require(StoppedPositions.make(unattended: Self.response()))
    #expect(stopped.body.key == StopText.stoppedBodyOne.key)
    #expect(stopped.note?.key == "kit.stop.lastKnownOne")
    let several = try #require(StoppedPositions.make(unattended: Self.response(positions: 2)))
    #expect(several.body.key == StopText.stoppedBody.key)
    #expect(several.note?.key == "kit.stop.lastKnown")
    #expect(stopped.offersStart)
    let one = try #require(StoppedPositions.make(unattended: Self.response(state: "running")))
    #expect(one.body.key == StopText.silentBodyOne.key)
    #expect(one.offersStart)
    let two = try #require(StoppedPositions.make(unattended: Self.response(state: "running", positions: 2)))
    #expect(two.body.key == StopText.silentBody.key)
    #expect(two.rows.map(\.symbol) == ["ABCD", "EFGH"])
    let unknown = try #require(StoppedPositions.make(unattended: Self.response(state: "hibernating", stale: false)))
    #expect(unknown.body.key == StopText.unknownBody.key)
    #expect(!unknown.offersStart)
    #expect(unknown.note?.key == "kit.stop.lastKnownTime")
  }
}
