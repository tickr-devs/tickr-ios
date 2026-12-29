import Foundation
import Testing
@testable import TickrKit

@Suite("The broker check of a recorded day")
struct RecordedDayTests {
  /// Why the bot found a day not clean: its records differed from the broker's.
  static let mismatch = #"[{"kind": "reconcile_mismatch", "text": "positions differ", "journal_seqs": [7]}]"#
  /// Another cause, which says nothing of the records.
  static let safetyExit = #"[{"kind": "safety_exit", "text": "sold for safety", "journal_seqs": [8]}]"#

  /// A day's clean-day verdict, with `causes` and why it is unknown (`cause`) as JSON.
  func clean(_ verdict: String, passes: Int, causes: String = "[]", cause: String = "null") throws -> CleanDay {
    let json = """
      {"verdict": "\(verdict)", "cause": \(cause), "causes": \(causes), "reconcile_rows": \(passes),
       "first_reconcile_at": null, "last_reconcile_at": "2026-11-13T20:59:00.000Z", "day_end_seq": 1}
      """
    return try Wire.decoder().decode(CleanDay.self, from: Data(json.utf8))
  }

  @Test("The broker check of a recorded day comes from its own verdict")
  func brokerCheck() throws {
    #expect(BrokerCheck(recorded: try clean("clean", passes: 3)) == .agrees)
    #expect(BrokerCheck(recorded: try clean("not_clean", passes: 3, causes: Self.mismatch)) == .fails)
    #expect(BrokerCheck(recorded: try clean("not_clean", passes: 3, causes: Self.safetyExit)) == .agrees)
    #expect(BrokerCheck(recorded: try clean("clean", passes: 0)) == .unknown)
    #expect(BrokerCheck(recorded: try clean("unknown", passes: 3)) == .unknown)
    #expect(BrokerCheck(recorded: nil) == .unknown)
  }

  /// The check stage's facts of a recorded day, as its details list them.
  func facts(_ clean: CleanDay) -> [StageDetail.Fact] {
    let sources = StageSources(flow: nil, skipped: nil, watching: nil, status: nil, settings: nil, clean: clean, checkHolds: true)
    return StageDetail.make(.reconcile, from: sources).facts
  }

  @Test("Its details say what the checks found and when the last one ran")
  func checkDetails() throws {
    let matched = facts(try clean("clean", passes: 3))
    #expect(matched.map(\.value) == [String(localized: L10n.stageMatch), "15:59"])
    #expect(matched.first?.tone == .green)
    let differed = facts(try clean("not_clean", passes: 3, causes: Self.mismatch))
    #expect(differed.map(\.value) == [String(localized: L10n.stageMismatch), "15:59"])
    #expect(differed.first?.tone == .red)
    // Without a verdict: the bot's own cause, never a match.
    let unknown = facts(try clean("unknown", passes: 3, cause: #""no day end was recorded""#))
    #expect(unknown.map(\.value) == ["no day end was recorded", "15:59"])
  }
}

@Suite("The versions that opened a recorded day's trades")
struct DayStrategiesTests {
  /// The fixture's day with one trade per item, closed a minute apart in `closing` order (the
  /// trades are listed the other way round); nil is a trade whose strategy was not recorded.
  func day(closing versions: [String?]) throws -> DayV1 {
    var day = try #require(JSONSerialization.jsonObject(with: fixture("day-v1.json")) as? [String: Any])
    let trade = try #require((day["trades"] as? [[String: Any]])?.first)
    let trades = versions.enumerated().map { index, version -> [String: Any] in
      var copy = trade
      copy["trade_id"] = "t-\(index)"
      copy["closed_at"] = "2026-11-16T15:1\(index):00.123Z"
      if let version {
        copy["strategy"] = ["name": "price-action", "version": version, "settings_version": NSNull()] as [String: Any]
      } else {
        copy["strategy"] = NSNull()
      }
      return copy
    }
    day["trades"] = Array(trades.reversed())
    return try Wire.decoder().decode(DayV1.self, from: JSONSerialization.data(withJSONObject: day))
  }

  @Test("Each version once, the one that closed a trade last at the end")
  func eachOnce() throws {
    #expect(try day(closing: ["2", "1", nil, "2"]).strategies.map(\.version) == ["1", "2"])
    #expect(try day(closing: ["2", "1"]).strategies.map(\.version) == ["2", "1"])
  }

  @Test("None when no trade names one")
  func none() throws {
    #expect(try day(closing: [nil, nil]).strategies.isEmpty)
    #expect(try day(closing: []).strategies.isEmpty)
  }
}
