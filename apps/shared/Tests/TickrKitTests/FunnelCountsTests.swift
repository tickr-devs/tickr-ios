import Foundation
import Testing

@testable import TickrKit

@Suite("Funnel counts")
struct FunnelCountsTests {
  /// Symbols that got as far as `furthest` and stand at `stage` (the same where it is nil).
  private struct Group {
    let furthest: String
    var stage: String?
    let state: String
    let count: Int
  }

  /// Four symbols end at the quote, one of them unchecked; three at the bars, two unchecked; twenty
  /// reach the model, seven dropped and five waiting; one is refused by risk; of seven bought two
  /// wait for their stops.
  private static let day: [Group] = [
    .init(furthest: "quote", state: "dropped", count: 3),
    .init(furthest: "quote", state: "not_reached", count: 1),
    .init(furthest: "bars", state: "dropped", count: 1),
    .init(furthest: "bars", state: "not_reached", count: 2),
    .init(furthest: "strategy", state: "dropped", count: 7),
    .init(furthest: "strategy", state: "waiting", count: 5),
    .init(furthest: "risk", state: "dropped", count: 1),
    .init(furthest: "order", state: "waiting", count: 2),
    .init(furthest: "stop", state: "passed", count: 5),
  ]

  /// The document of `groups`, its stages counted as the bot counts them: `furthest` at or beyond.
  private func symbols(_ groups: [Group] = day) throws -> SymbolsV1 {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("symbols-v1.json")) as? [String: Any])
    let rows = try #require(object["rows"] as? [[String: Any]])
    let template = try #require(rows.first { $0["symbol"] as? String == "QRST" })
    var made: [[String: Any]] = []
    for group in groups {
      for _ in 0..<group.count {
        var row = template
        row["symbol"] = "S\(made.count)"
        row["furthest"] = group.furthest
        row["stage"] = group.stage ?? group.furthest
        row["state"] = group.state
        made.append(row)
      }
    }
    object["rows"] = made
    let order = SymbolStage.allCases.map(\.rawValue)
    object["stages"] = order.enumerated().map { place, stage in
      ["stage": stage, "count": groups.filter { (order.firstIndex(of: $0.furthest) ?? 0) >= place }.map(\.count).reduce(0, +)]
    }
    return try Wire.decoder().decode(SymbolsV1.self, from: JSONSerialization.data(withJSONObject: object))
  }

  @Test("A count less its dropped and its waiting is the next count")
  func addsUp() throws {
    let counts = FunnelCounts(flow: nil, symbols: try symbols())
    for (stage, next) in [
      (SymbolStage.quote, SymbolStage.bars), (.bars, .strategy), (.strategy, .risk), (.risk, .order), (.order, .stop),
    ] {
      let left = try #require(counts.count(stage)) - (counts.dropped(stage) ?? 0) - (counts.waiting(stage) ?? 0)
      #expect(left == counts.count(next))
    }
    #expect(counts.note(.bars) == "−1 · 2 wait")
    #expect(counts.note(.strategy) == "−7 · 5 wait")
    #expect(counts.note(.risk) == "−1")
    #expect(counts.note(.order) == "2 wait")
    #expect(counts.note(.stop) == nil)
  }

  @Test("A symbol dropped at an earlier stage than it once reached: the funnel and the stage's list agree")
  func droppedAgainEarlier() throws {
    let read = try symbols([
      .init(furthest: "quote", state: "dropped", count: 2),
      .init(furthest: "risk", stage: "quote", state: "dropped", count: 1),
      .init(furthest: "order", state: "waiting", count: 1),
    ])
    let counts = FunnelCounts(flow: nil, symbols: read)
    #expect(counts.dropped(.quote) == 2)
    #expect(SymbolsBoard.rows(read.rows, stage: .quote, filter: .droppedHere, sort: .symbol).count == 2)
    #expect(counts.leftOut(.quote).map(\.symbol) == ["S0", "S1"])
    #expect(counts.dropped(.risk) == nil && counts.waiting(.risk) == 1)
    #expect(try #require(counts.count(.risk)) - 1 == counts.count(.order))
  }

  @Test("A symbol dropped at the stop: the stage has no note, so it names no symbols either", arguments: [
    SymbolStage.stop, .screeners,
  ])
  func withoutNote(stage: SymbolStage) throws {
    let read = try symbols([.init(furthest: stage.rawValue, state: "dropped", count: 1)])
    #expect(read.rows.contains { SymbolsBoard.dropped($0, stage) })
    let counts = FunnelCounts(flow: nil, symbols: read)
    #expect(counts.note(stage) == nil && counts.leftOut(stage).isEmpty)
  }

  @Test("Until the symbols are read the live flow's left-out ones are counted, the same ones named")
  func marksStandIn() throws {
    let marks = [
      FlowMark(id: "AAAA", stage: .universe, refused: true, note: "Price too low"), FlowMark(id: "BBBB", stage: .universe),
      FlowMark(id: "CCCC", stage: .risk, refused: true),
    ]
    let unread = FunnelCounts(flow: nil, symbols: nil, marks: marks)
    #expect(unread.note(.universe) == "−1" && unread.note(.risk) == "−1" && unread.note(.bars) == nil)
    #expect(unread.leftOut(.universe).map(\.why) == ["Price too low"])
    #expect(FunnelCounts(flow: nil, symbols: try symbols(), marks: marks).leftOut(.universe).isEmpty)
  }

  @Test("As many are counted as are named, at every stage")
  func countsWhatItNames() throws {
    let marks = [FlowMark(id: "AAAA", stage: .universe, refused: true), FlowMark(id: "BBBB", stage: .risk, refused: true)]
    for counts in [FunnelCounts(flow: nil, symbols: try symbols()), FunnelCounts(flow: nil, symbols: nil, marks: marks)] {
      #expect(SymbolStage.allCases.contains { counts.dropped($0) != nil })
      for stage in SymbolStage.allCases { #expect((counts.dropped(stage) ?? 0) == counts.leftOut(stage).count) }
    }
  }

  @Test("Bought counts symbols; the buys stand beside it only when one was bought twice")
  func buys() throws {
    let flow = try Wire.decoder().decode(FlowV1.self, from: fixture("flow-v1.refused.json"))
    let counts = FunnelCounts(flow: flow, symbols: nil)
    #expect(counts.count(.order) == 2)
    #expect(counts.note(.order) == "3 buys")
    // Its stop stage holds two trades of one symbol.
    #expect(counts.count(.stop) == 1)
    let once = FunnelCounts(flow: try Wire.decoder().decode(FlowV1.self, from: fixture("flow-v1.json")), symbols: nil)
    #expect(once.count(.order) == 3 && once.note(.order) == nil)
  }

  @Test("Nothing read, nothing said")
  func unread() {
    let counts = FunnelCounts(flow: nil, symbols: nil)
    #expect(SymbolStage.allCases.allSatisfy { counts.count($0) == nil && counts.note($0) == nil })
  }
}
