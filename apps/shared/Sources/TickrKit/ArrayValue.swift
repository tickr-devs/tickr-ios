import Foundation

public extension Array {
  /// The element at `index`, or nil where the array holds no such index. A chart line or study
  /// is read at a candle's index; drawing code reads it with this instead of trapping where the
  /// line holds fewer values than the candles.
  func value(at index: Int) -> Element? {
    indices.contains(index) ? self[index] : nil
  }
}
