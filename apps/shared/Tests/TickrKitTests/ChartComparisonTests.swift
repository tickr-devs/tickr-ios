import Foundation
import Testing
@testable import TickrKit

@Suite("Comparison of symbols")
struct ChartComparisonTests {
  /// One-minute candles closing at `closes`; a nil is a minute without trades.
  static func candles(_ closes: [Double?]) -> [Candle] {
    closes.enumerated().compactMap { minute, close in
      close.map { close in
        let start = Date(timeIntervalSince1970: 1_800_000_000 + Double(minute) * 60)
        return Candle(
          start: start, end: start.addingTimeInterval(60), open: close, high: close, low: close, close: close, volume: 1)
      }
    }
  }

  static func comparison(_ others: [Double?]...) -> ChartComparison {
    ChartComparison(
      candles: candles([10, 11, 12, 13]), others: others.enumerated().map { place, closes in
        ChartComparison.Other(symbol: "WXYZ", place: place, candles: candles(closes))
      })
  }

  @Test("A line starts at the left edge and moves by its own percent")
  func starts() {
    let comparison = Self.comparison([100, 200, 300, 100])
    #expect(comparison.lines(0..<4).first?.prices == [10, 20, 30, 10])
    // The candles beside the screen are drawn on the same scale, so a scroll meets no bare edge.
    #expect(comparison.lines(1..<3).first?.prices == [5.5, 11, 16.5, 5.5])
    #expect(comparison.change(12, 0..<4).map { abs($0 - 0.2) < 1e-9 } == true)
  }

  @Test("A minute without trades keeps the last price; before the first trade there is no line")
  func gaps() {
    let lines = Self.comparison([100, nil, 150, nil], [nil, 50, 100, 50]).lines(0..<4)
    #expect(lines[0].prices == [10, 10, 15, 15])
    #expect(lines[1].prices == [nil, 10, 20, 10] && lines.map(\.place) == [0, 1])
    // Traded before the screen, not on it: a flat line at 0%.
    #expect(Self.comparison([100, nil, nil, nil]).lines(1..<4).first?.prices == [11, 11, 11, 11])
  }

  @Test("A symbol without a trade has no line, a window without candles has none at all")
  func none() {
    #expect(Self.comparison([nil, nil, nil, nil]).lines(0..<4).first?.prices == [nil, nil, nil, nil])
    #expect(Self.comparison([1]).lines(7..<9).isEmpty)
  }
}
