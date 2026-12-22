import Foundation
import Testing

@testable import TickrKit

@Suite("Funnel counts")
struct FunnelCountsTests {
  /// Twenty symbols at the model, seven dropped, five waiting, one refused by risk, seven bought;
  /// one of them twice.
  private func symbols() throws -> SymbolsV1 {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("symbols-v1.json")) as? [String: Any])
    let rows = try #require(object["rows"] as? [[String: Any]])
    let template = try #require(rows.first { $0["symbol"] as? String == "QRST" })
    let groups: [(furthest: String, state: String, count: Int)] = [
      ("strategy", "dropped", 7), ("strategy", "waiting", 5), ("risk", "dropped", 1), ("stop", "passed", 7),
    ]
    var made: [[String: Any]] = []
    for group in groups {
      for _ in 0..<group.count {
        var row = template
        row["symbol"] = "S\(made.count)"
        row["furthest"] = group.furthest
        row["stage"] = group.furthest
        row["state"] = group.state
        made.append(row)
      }
    }
    object["rows"] = made
    let counts = ["strategy": 20, "risk": 8, "order": 7, "stop": 7]
    object["stages"] = try #require(object["stages"] as? [[String: Any]]).map { stage in
      stage.merging(["count": counts[stage["stage"] as? String ?? ""] ?? made.count]) { $1 }
    }
    return try Wire.decoder().decode(SymbolsV1.self, from: JSONSerialization.data(withJSONObject: object))
  }

  @Test("A count less its dropped and its waiting is the next count")
  func addsUp() throws {
    let counts = FunnelCounts(flow: nil, symbols: try symbols())
    for (stage, next) in [(SymbolStage.strategy, SymbolStage.risk), (.risk, .order)] {
      let left = try #require(counts.count(stage)) - (counts.dropped(stage) ?? 0) - (counts.waiting(stage) ?? 0)
      #expect(left == counts.count(next))
    }
    #expect(counts.note(.strategy) == "−7 · 5 wait")
    #expect(counts.note(.risk) == "−1")
    #expect(counts.note(.order) == nil)
  }

  @Test("Bought counts symbols; the buys stand beside it only when one was bought twice")
  func buys() throws {
    let flow = try Wire.decoder().decode(FlowV1.self, from: fixture("flow-v1.refused.json"))
    let counts = FunnelCounts(flow: flow, symbols: nil)
    #expect(counts.count(.order) == 2)
    #expect(counts.note(.order) == "3 buys")
    let once = FunnelCounts(flow: try Wire.decoder().decode(FlowV1.self, from: fixture("flow-v1.json")), symbols: nil)
    #expect(once.count(.order) == 3 && once.note(.order) == nil)
  }

  @Test("Nothing read, nothing said")
  func unread() {
    let counts = FunnelCounts(flow: nil, symbols: nil)
    #expect(SymbolStage.allCases.allSatisfy { counts.count($0) == nil && counts.note($0) == nil })
  }
}
