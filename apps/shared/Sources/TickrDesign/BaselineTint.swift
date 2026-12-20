import SwiftUI

/// The colour of the baseline chart type's line: rising colour above its level, falling colour
/// below it, turning exactly where the line crosses the level.
public enum BaselineTint {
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
