import Foundation
import Testing
@testable import TickrKit

@Suite("The broker check of a recorded day")
struct RecordedDayTests {
  /// A day's clean-day verdict, with `causes` as JSON.
  func clean(_ verdict: String, passes: Int, causes: String = "[]") throws -> CleanDay {
    let json = """
      {"verdict": "\(verdict)", "cause": null, "causes": \(causes), "reconcile_rows": \(passes),
       "first_reconcile_at": null, "last_reconcile_at": "2026-11-13T20:59:00.000Z", "day_end_seq": 1}
      """
    return try Wire.decoder().decode(CleanDay.self, from: Data(json.utf8))
  }

  @Test("The broker check of a recorded day comes from its own verdict")
  func brokerCheck() throws {
    #expect(BrokerCheck(recorded: try clean("clean", passes: 3)) == .agrees)
    #expect(BrokerCheck(recorded: try clean("clean", passes: 0)) == .unknown)
    #expect(BrokerCheck(recorded: try clean("unknown", passes: 3)) == .unknown)
    #expect(BrokerCheck(recorded: nil) == .unknown)
  }

  @Test("Its details say what the checks found and when the last one ran")
  func checkDetails() throws {
    let sources = StageSources(flow: nil, skipped: nil, watching: nil, status: nil, settings: nil,
      clean: try clean("clean", passes: 3))
    let facts = StageDetail.make(.reconcile, from: sources).facts
    #expect(facts.map(\.value) == [String(localized: L10n.stageMatch), "15:59"])
  }
}
