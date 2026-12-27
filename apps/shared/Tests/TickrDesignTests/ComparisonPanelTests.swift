import Foundation
import Testing
@testable import TickrDesign
@testable import TickrKit

@MainActor
@Suite("The panel and the scale of compared symbols")
struct ComparisonPanelTests {
  private func panel(_ session: ComparisonSession, _ symbols: [String], shown: String?) -> ComparisonPanel {
    ComparisonPanel(session: session, symbols: symbols, shown: shown, popover: false, close: {},
      back: (label: ComparisonWords.title, action: {}))
  }

  @Test("The chart's own symbol is left out; a chosen one the day no longer lists stays in reach")
  func symbols() {
    let session = ComparisonSession()
    session.toggle("WXYZ")
    #expect(panel(session, ["ABCD", "EFGH"], shown: "ABCD").symbols == ["WXYZ", "EFGH"])
  }

  @Test("A long list opens with its first symbols and the chosen ones after them")
  func offered() {
    let symbols = (0...Tokens.Comparison.symbolsShown + 1).map { "S\($0)" }
    let first = Array(symbols.prefix(Tokens.Comparison.symbolsShown))
    let last = symbols[symbols.count - 1]
    #expect(ComparisonPanel.offered(symbols, chosen: ["S0", last]) == first + [last])
    #expect(ComparisonPanel.offered(first, chosen: ["S0"]) == first)
  }

  @Test("One decimal, none where it would read 100.0%, two on a narrow scale", arguments: [
    (0.083, 0.2, "+8.3%"), (-0.025, 0.2, "\u{2212}2.5%"), (0.9994, 2.0, "+99.9%"), (0.9996, 2.0, "+100%"), (1.284, 2.0, "+128%"),
    (0.0015, 0.005, "+0.15%"), (0.0015, 0.02, "+0.2%"), (0.3012, 0.005, "+30.1%"),
  ])
  func percent(change: Double, span: Double, shown: String) {
    #expect(ComparisonLook.percent(change, span: span) == shown)
  }

  @Test("Labels a gridline apart read apart on a quiet stretch; a price without a start has no percent")
  func quietStretch() throws {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let candle = Candle(start: start, end: start.addingTimeInterval(60), open: 100, high: 100, low: 100, close: 100, volume: 1)
    let comparison = ChartComparison(candles: [candle], others: [])
    let scale = try #require(PercentScale(comparison, shown: 0..<1, prices: 99.9...100.2))
    #expect([100, 100.05, 100.1, 100.15].map(scale.text) == ["0.00%", "+0.05%", "+0.10%", "+0.15%"])
    #expect(PercentScale(comparison, shown: 0..<0, prices: 99.9...100.2) == nil)
    #expect(PercentScale(nil, shown: 0..<1, prices: 99.9...100.2) == nil)
  }
}
