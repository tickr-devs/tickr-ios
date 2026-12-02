import Foundation

/// How many rows fit a card's height (`CappedList`).
public enum RowFit {
  /// How many rows, stacked `spacing` apart, fit in `available` points: each row at its measured
  /// height (`heights`, in the card's order), a row not measured yet at the tallest measured one.
  /// At least one row when there is any; `fallback` until the space or every row is unmeasured.
  public static func count(_ heights: [Double?], available: Double, spacing: Double, fallback: Int) -> Int {
    guard !heights.isEmpty else { return 0 }
    guard available > 0, let tallest = heights.compactMap({ $0 }).max() else {
      return min(fallback, heights.count)
    }
    var used = 0.0
    var count = 0
    for height in heights {
      let next = used + (count == 0 ? 0 : spacing) + (height ?? tallest)
      if next > available { break }
      used = next
      count += 1
    }
    return max(count, 1)
  }
}
