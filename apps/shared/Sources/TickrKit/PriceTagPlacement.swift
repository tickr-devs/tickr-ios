import Foundation

/// Where price tags (the last price, entries, stops) sit on the price pane's scale: each at its
/// price when the whole tag fits in the price area on screen, else pinned to the nearer edge of
/// that area, so a tag never hangs below the plot or over the volume bars; tags that would
/// touch are then pushed apart, still inside the area. When the area is too short for all of
/// them, only the most important tags that fit are kept, so every tag shown is readable and no
/// two share a place on the scale. A tag always reads its own price.
public enum PriceTagPlacement {
  /// How many tags a tall tag counts as: its own and the countdown's under it.
  static let tallTags = 2

  /// The scale value to draw a tag for `price` at, given the prices from the bottom to the top
  /// of the price area (`prices`) and half a tag's height in price units (`halfHeight`). When a
  /// tag is taller than the whole area it sits in the area's middle.
  public static func position(of price: Double, in prices: ClosedRange<Double>, halfHeight: Double) -> Double {
    let lowest = prices.lowerBound + halfHeight
    let highest = prices.upperBound - halfHeight
    guard lowest <= highest else { return (prices.lowerBound + prices.upperBound) / 2 }
    return min(max(price, lowest), highest)
  }

  /// How many tags fit a whole tag apart in `area`: at least one, so the most important tag
  /// is always shown (in the area's middle when it is taller than the area), and at most `count`.
  public static func room(for count: Int, in area: ClosedRange<Double>, halfHeight: Double) -> Int {
    let height = halfHeight + halfHeight
    guard count > 1, height > 0 else { return min(count, 1) }
    let span = area.upperBound - area.lowerBound - height
    guard span >= 0 else { return 1 }
    let fit = (span / height).rounded(.down) + 1
    return fit >= Double(count) ? count : Int(fit)
  }

  /// The scale values to draw tags for `prices` at, in the same order, with the most important
  /// tag first. Only the first `room(for:in:halfHeight:)` tags are placed; the rest are `nil`
  /// and not drawn. The placed ones go as by `position(of:in:halfHeight:)`, then, lowest first,
  /// are pushed up until each is a whole tag above the one below it, and from the top back down
  /// where that ran past the area's top; should rounding still leave the lowest below the area,
  /// they are spread evenly from its bottom to its top. Placed values are always distinct.
  ///
  /// With `tallFirst`, the first tag carries a second tag's height under its price (the last
  /// price with the forming candle's countdown hanging under it): the other tags keep clear of
  /// both, and both stay inside the area. It counts as two tags when deciding how many fit; in an
  /// area with room for only one tag it is placed as an ordinary tag (`tallFits` says whether
  /// it was placed tall).
  public static func positions(
    of prices: [Double], in area: ClosedRange<Double>, halfHeight: Double, tallFirst: Bool = false
  ) -> [Double?] {
    let tall = tallFirst && tallFits(in: area, halfHeight: halfHeight) && !prices.isEmpty
    let kept = tall
      ? room(for: prices.count + 1, in: area, halfHeight: halfHeight) - 1
      : room(for: prices.count, in: area, halfHeight: halfHeight)
    // Each tag as its middle and half its height; the tall one's middle is half a tag below its
    // price, its half height a whole tag.
    let below = { (index: Int) in tall && index == 0 ? halfHeight : 0 }
    let half = { (index: Int) in tall && index == 0 ? halfHeight + halfHeight : halfHeight }
    let order = prices.indices.prefix(kept).sorted {
      (prices[$0] - below($0), $0) < (prices[$1] - below($1), $1)
    }
    let halves = order.map(half)
    var shown = order.map { position(of: prices[$0] - below($0), in: area, halfHeight: half($0)) }
    var placed = [Double?](repeating: nil, count: prices.count)
    guard let top = shown.indices.last, top > 0 else {
      for (rank, index) in order.enumerated() { placed[index] = shown[rank] + below(index) }
      return placed
    }
    for rank in shown.indices.dropFirst() {
      shown[rank] = max(shown[rank], shown[rank - 1] + halves[rank - 1] + halves[rank])
    }
    shown[top] = min(shown[top], area.upperBound - halves[top])
    for rank in shown.indices.reversed().dropFirst() {
      shown[rank] = min(shown[rank], shown[rank + 1] - halves[rank + 1] - halves[rank])
    }
    if shown[0] < area.lowerBound + halves[0] {
      let halfSum = halves.reduce(0, +)
      let gap = max(area.upperBound - area.lowerBound - halfSum - halfSum, 0) / Double(top)
      shown[0] = area.lowerBound + halves[0]
      for rank in shown.indices.dropFirst() {
        shown[rank] = shown[rank - 1] + halves[rank - 1] + halves[rank] + gap
      }
    }
    for (rank, index) in order.enumerated() {
      placed[index] = shown[rank] + below(index)
    }
    return placed
  }

  /// Whether a tag two tags tall (the last price with its countdown) fits in `area`.
  public static func tallFits(in area: ClosedRange<Double>, halfHeight: Double) -> Bool {
    room(for: tallTags, in: area, halfHeight: halfHeight) == tallTags
  }
}
