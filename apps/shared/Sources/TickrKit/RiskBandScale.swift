import Foundation

/// The price scale of a position's risk band: the entry and the stop as two levels with the price
/// since the fill, measured in R (entry to stop), so the entry sits near the middle and the stop
/// near the bottom with room under it.
public struct RiskBandScale: Equatable, Sendable {
  /// Room shown above the entry and below the stop, in R, as the design spaces them.
  static let roomAbove: Decimal = 1.15
  static let roomBelow: Decimal = 0.55
  /// Space kept above the highest and below the lowest price when the scale has no R, as a
  /// fraction of the height.
  static let inset: CGFloat = 0.12
  /// Where everything sits when the scale has no range (one price only), as a fraction from the top.
  static let middle: CGFloat = 0.5
  /// Room a level's label takes on its side of the line at the largest text size of the band, in points.
  static let labelRoom: CGFloat = 20

  let entry: Decimal
  let stop: Decimal?
  /// Highest and lowest price since the fill; nil without bars.
  let high: Decimal?
  let low: Decimal?

  public init(entry: Decimal, stop: Decimal?, high: Decimal?, low: Decimal?) {
    self.entry = entry
    self.stop = stop
    self.high = high
    self.low = low
  }

  /// Whether the entry is the upper level: its label stands on its line and the stop's hangs under
  /// its own; the other way round for a stop above the entry.
  public var entryIsUpper: Bool { stop.map { $0 <= entry } ?? true }

  /// Where `price` sits in a drawing `height` points tall, from its top. A price many R away
  /// squeezes both levels against an edge: the scale then starts or ends short of that edge, so the
  /// label there (above the upper level, under the lower one) stays in the drawing.
  public func y(of price: Decimal, height: CGFloat) -> CGFloat {
    let (start, end) = ends(height: height)
    return start + level(of: price) * (end - start)
  }

  /// Where the scale's highest and lowest price sit, in points from the top of the drawing: its
  /// edges, or inside them where a level's label needs the room.
  private func ends(height: CGFloat) -> (start: CGFloat, end: CGFloat) {
    let upper = level(of: max(entry, stop ?? entry))
    let highest = Self.labelRoom
    let lowest = height - Self.labelRoom
    // The scale's far end stays at its edge while the near one moves in.
    let start = upper * height < highest ? (highest - upper * height) / (1 - upper) : 0
    guard let stop else { return (start, height) }
    let lower = level(of: min(entry, stop))
    if start + lower * (height - start) <= lowest { return (start, height) }
    let end = lowest / lower
    if upper * end >= highest || upper == lower { return (0, end) }
    // Both labels need their room: the two levels stand exactly at its ends.
    let length = (lowest - highest) / (lower - upper)
    return (highest - upper * length, highest + (1 - upper) * length)
  }

  /// Entry minus stop, when the stop is below the entry.
  private var risk: Decimal? {
    guard let stop, stop < entry else { return nil }
    return entry - stop
  }

  /// Highest and lowest price the drawing must show.
  private var top: Decimal {
    max(risk.map { entry + $0 * Self.roomAbove } ?? max(stop ?? entry, entry), high ?? entry)
  }
  private var bottom: Decimal {
    min(risk.map { entry - $0 - $0 * Self.roomBelow } ?? min(stop ?? entry, entry), low ?? entry)
  }

  /// Where `price` sits, as a fraction of the height from the top.
  private func level(of price: Decimal) -> CGFloat {
    let range = top - bottom
    guard range > 0 else { return Self.middle }
    let share = CGFloat(NSDecimalNumber(decimal: (top - price) / range).doubleValue)
    let inset = risk == nil ? Self.inset : 0
    return inset + share * (1 - inset - inset)
  }
}
