import Foundation
import Observation

/// The crosshair two charts share: the moment pointed at in one shows in the other.
@MainActor @Observable
public final class ChartSync {
  public enum Half: Hashable, Sendable {
    case first, second
  }

  private struct Point: Equatable {
    let time: Date
    let half: Half
  }

  private var point: Point?

  public init() {}

  /// The real time of the candle pointed at in `half`; nil when it is let go.
  public func point(_ time: Date?, in half: Half) {
    if let time {
      point = Point(time: time, half: half)
    } else if point?.half == half {
      point = nil
    }
  }

  /// Index in `candles` (real times, of `half`) of the one that holds the moment pointed at in the
  /// other chart; nil while none does. Minutes only: a day says nothing about a minute in it.
  public func index(in candles: [Candle], _ timeframe: Timeframe, of half: Half) -> Int? {
    guard timeframe.isIntraday, let point, point.half != half,
      let index = candles.lastIndex(where: { $0.start <= point.time }), point.time < candles[index].end else { return nil }
    return index
  }
}
