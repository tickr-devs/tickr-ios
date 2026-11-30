import CoreGraphics

/// Where the labels in a chart's side column go: each as near its level as it can be, never
/// closer than `spacing` to the next, all inside the column's height. Two labels that would
/// touch keep their order by level; a label of lower `rank` goes above one it ties with, so
/// "now" stands above "entry" when the price sits on the entry.
public enum GutterLabels {
  /// A group's middle: its labels sit evenly either side of it.
  static let half: CGFloat = 0.5

  public struct Label: Equatable, Sendable {
    /// The level's height in the plot, from its top.
    public let y: CGFloat
    /// Lower goes above a label it would touch.
    public let rank: Int

    public init(y: CGFloat, rank: Int) {
      self.y = y
      self.rank = rank
    }
  }

  /// The labels' centres, in the order given.
  public static func place(_ labels: [Label], spacing: CGFloat, height: CGFloat) -> [CGFloat] {
    guard !labels.isEmpty else { return [] }
    let sequence = order(labels, spacing: spacing)
    var ys = sequence.map { min(max(labels[$0].y, 0), height) }
    centreGroups(&ys, spacing: spacing)
    keepApart(&ys, spacing: spacing, height: height)
    var placed = [CGFloat](repeating: 0, count: labels.count)
    for (slot, label) in sequence.enumerated() { placed[label] = ys[slot] }
    return placed
  }

  /// The labels' indices top to bottom: by level, and within touching distance by rank.
  static func order(_ labels: [Label], spacing: CGFloat) -> [Int] {
    var order = Array(labels.indices).sorted { labels[$0].y < labels[$1].y }
    var swapped = true
    while swapped {
      swapped = false
      for index in 0..<(order.count - 1) {
        let upper = labels[order[index]]
        let lower = labels[order[index + 1]]
        if lower.y - upper.y < spacing && lower.rank < upper.rank {
          order.swapAt(index, index + 1)
          swapped = true
        }
      }
    }
    return order
  }

  /// Each group of touching labels spread evenly around its levels' middle.
  static func centreGroups(_ ys: inout [CGFloat], spacing: CGFloat) {
    var start = 0
    while start < ys.count {
      var end = start
      while end + 1 < ys.count && ys[end + 1] - ys[end] < spacing { end += 1 }
      if end > start {
        let middle = ys[start...end].reduce(0, +) / CGFloat(end - start + 1)
        for index in start...end { ys[index] = middle + (CGFloat(index - start) - CGFloat(end - start) * half) * spacing }
      }
      start = end + 1
    }
  }

  /// Pushed down to `spacing` apart from the top, then back up from the bottom.
  static func keepApart(_ ys: inout [CGFloat], spacing: CGFloat, height: CGFloat) {
    ys[0] = max(ys[0], 0)
    for index in 1..<ys.count { ys[index] = max(ys[index], ys[index - 1] + spacing) }
    ys[ys.count - 1] = min(ys[ys.count - 1], height)
    for index in ys.indices.dropLast().reversed() { ys[index] = min(ys[index], ys[index + 1] - spacing) }
  }
}
