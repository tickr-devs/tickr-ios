import Foundation
import Testing
@testable import TickrKit

@Suite("What if each skipped setup had been entered")
struct WhatIfSummaryTests {
  func skipped() throws -> [SkippedSignalV1] {
    try Wire.decoder().decode(SkippedV1.self, from: fixture("skipped-v1.json")).signals
  }

  @Test("Replayed setups add up; one that could not run is counted apart")
  func fixtureDay() throws {
    let summary = try #require(WhatIfSummary.make(SkippedGroup.make(try skipped())))
    #expect(summary.resultUsd == Decimal(string: "10.85"))
    #expect(summary.wins == 1)
    #expect(summary.losses == 1)
    #expect(summary.notReplayed == 1)
  }

  @Test("A repeat of the same setup is not a second trade")
  func repeatsCountOnce() throws {
    let abcd = try #require(try skipped().first { $0.symbol == "ABCD" })
    let summary = try #require(WhatIfSummary.make([SkippedGroup(signals: [abcd, abcd])]))
    #expect(summary.losses == 1)
    #expect(summary.resultUsd == Decimal(string: "-6.20"))
  }

  @Test("A replay with dollars and no R counts as replayed: the total is in dollars")
  func dollarsWithoutR() throws {
    var day = try #require(try JSONSerialization.jsonObject(with: fixture("skipped-v1.json")) as? [String: Any])
    var signals = try #require(day["signals"] as? [[String: Any]])
    let index = try #require(signals.firstIndex { $0["symbol"] as? String == "ABCD" })
    var whatIf = try #require(signals[index]["what_if"] as? [String: Any])
    whatIf["result_r"] = NSNull()
    signals[index]["what_if"] = whatIf
    day["signals"] = signals
    let read = try Wire.decoder().decode(SkippedV1.self, from: JSONSerialization.data(withJSONObject: day)).signals
    let summary = try #require(WhatIfSummary.make(SkippedGroup.make(read)))
    #expect(summary.resultUsd == Decimal(string: "10.85"))
    #expect(summary.losses == 1)
    #expect(summary.notReplayed == 1)
  }

  @Test("No skipped setup, no summary")
  func empty() {
    #expect(WhatIfSummary.make([]) == nil)
  }
}
