import SwiftUI

/// The colour of the baseline chart type's line: rising colour above its level, falling colour
/// below it, turning exactly where the line crosses the level.
public enum BaselineTint {
  /// A point of the baseline line: a candle's close at its middle, or where the line crosses
  /// the level.
  public struct Point: Identifiable, Equatable, Sendable {
    public let time: Date
    public let price: Double
    public var id: Date { time }

    public init(time: Date, price: Double) {
      self.time = time
      self.price = price
    }
  }

  /// The points with one more, at the level, wherever the straight line between two of them
  /// crosses it: there the fill above the level and the fill below it both end, as the line
  /// changes colour.
  public static func crossings(_ closes: [(time: Date, price: Double)], level: Double) -> [Point] {
    var points: [Point] = []
    points.reserveCapacity(closes.count)
    for (index, close) in closes.enumerated() {
      if index > 0 {
        let before = closes[index - 1]
        let crosses = (before.price - level) * (close.price - level) < 0
        if crosses {
          let share = (level - before.price) / (close.price - before.price)
          let gap = close.time.timeIntervalSince(before.time)
          points.append(Point(time: before.time.addingTimeInterval(gap * share), price: level))
        }
      }
      points.append(Point(time: close.time, price: close.price))
    }
    return points
  }

  /// Where the level falls in the line's own box, from its top (the highest close, 0) to its
  /// bottom (the lowest close, 1). A level above every close gives 0, below every close 1.
  public static func levelStop(closes: [Double], level: Double) -> Double {
    guard let high = closes.max(), let low = closes.min() else { return 1 }
    guard high > low else { return level <= high ? 1 : 0 }
    return min(max((high - level) / (high - low), 0), 1)
  }

  /// A top-to-bottom gradient for a `LineMark` of these closes; Swift Charts lays a line's
  /// gradient over the line's own box, so the hard stop sits on the level.
  public static func gradient(closes: [Double], level: Double) -> LinearGradient {
    let stop = levelStop(closes: closes, level: level)
    return LinearGradient(
      stops: [
        .init(color: Palette.candleUp, location: 0),
        .init(color: Palette.candleUp, location: stop),
        .init(color: Palette.candleDown, location: stop),
        .init(color: Palette.candleDown, location: 1),
      ],
      startPoint: .top, endPoint: .bottom)
  }
}
