import Foundation
import Testing
@testable import TickrKit

@MainActor
@Suite("The crosshair two charts share")
struct ChartSyncTests {
  /// Candles of `minutes` back to back.
  static func candles(_ minutes: Int, count: Int) -> [Candle] {
    (0..<count).map { index in
      let start = Date(timeIntervalSince1970: 1_800_000_000 + Double(index * minutes) * 60)
      return Candle(start: start, end: start.addingTimeInterval(Double(minutes) * 60), open: 1, high: 1, low: 1, close: 1,
        volume: 1)
    }
  }

  @Test("A minute pointed at in one chart is found in the other's longer candle, never in its own")
  func across() {
    let link = ChartSync(), minutes = Self.candles(1, count: 12), fives = Self.candles(5, count: 2)
    link.point(minutes[7].start, in: .first)
    #expect(link.index(in: fives, .m5, of: .second) == 1 && link.index(in: minutes, .m1, of: .first) == nil)
    link.point(minutes[11].start, in: .first)
    #expect(link.index(in: fives, .m5, of: .second) == nil)
    #expect(link.index(in: fives, .d1, of: .second) == nil)
  }

  @Test("Letting go clears only what the same chart pointed at")
  func letGo() {
    let link = ChartSync(), minutes = Self.candles(1, count: 3)
    link.point(minutes[1].start, in: .second)
    link.point(nil, in: .first)
    #expect(link.index(in: minutes, .m1, of: .first) == 1)
    link.point(nil, in: .second)
    #expect(link.index(in: minutes, .m1, of: .first) == nil)
  }
}
