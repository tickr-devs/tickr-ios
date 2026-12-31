import SwiftUI

/// Tiles in equal columns: at most `most` across, fewer when a tile would be narrower than `least` or than
/// what its content cannot do without. Holds the Risk screen's position tiles, so a stop and its price never
/// come apart in a narrow card, and the recorded days of Settings, so no word or date of theirs breaks.
struct SlotGrid: Layout {
  let most: Int
  /// Least width of a tile, in points, where its content needs no more.
  let least: CGFloat
  let spacing: CGFloat

  /// How many columns a card `width` points wide has room for.
  static func columns(width: CGFloat, most: Int, least: CGFloat, spacing: CGFloat) -> Int {
    guard width.isFinite else { return most }
    return min(max(Int((width + spacing) / (least + spacing)), 1), most)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let least = needed(subviews)
    let ideal = least * CGFloat(most) + spacing * CGFloat(most - 1)
    let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal
    let rows = rows(width: width, least: least, subviews: subviews)
    return CGSize(width: width, height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0)))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let least = needed(subviews)
    let tile = tileWidth(bounds.width, least: least)
    var y = bounds.minY
    for row in rows(width: bounds.width, least: least, subviews: subviews) {
      for (column, index) in row.tiles.enumerated() {
        subviews[index].place(at: CGPoint(x: bounds.minX + CGFloat(column) * (tile + spacing), y: y),
          proposal: ProposedViewSize(width: tile, height: nil))
      }
      y += row.height + spacing
    }
  }

  /// The least width every tile keeps its content whole at: `least`, or the widest tile's own least width.
  private func needed(_ subviews: Subviews) -> CGFloat {
    subviews.map { $0.sizeThatFits(.zero).width }.reduce(least, max)
  }

  private func tileWidth(_ width: CGFloat, least: CGFloat) -> CGFloat {
    let columns = CGFloat(Self.columns(width: width, most: most, least: least, spacing: spacing))
    return max((width - spacing * (columns - 1)) / columns, 0)
  }

  private struct Row {
    let tiles: Range<Int>
    let height: CGFloat
  }

  private func rows(width: CGFloat, least: CGFloat, subviews: Subviews) -> [Row] {
    let columns = Self.columns(width: width, most: most, least: least, spacing: spacing)
    let offer = ProposedViewSize(width: tileWidth(width, least: least), height: nil)
    return stride(from: 0, to: subviews.count, by: columns).map { start in
      let tiles = start..<min(start + columns, subviews.count)
      return Row(tiles: tiles, height: tiles.map { subviews[$0].sizeThatFits(offer).height }.max() ?? 0)
    }
  }
}
