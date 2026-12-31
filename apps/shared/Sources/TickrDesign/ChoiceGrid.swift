import SwiftUI

/// `ChoiceCell`s in columns of one width, those side by side as tall as the tallest of them: a name
/// of two lines ("Colored bar") made its cell taller than the ones beside it. At accessibility text
/// sizes one under another, where side by side the names would break inside words.
public struct ChoiceGrid<Cells: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let columns: Int?
  let cells: Cells

  /// `columns`: cells across; nil puts them all in one row.
  public init(columns: Int? = nil, @ViewBuilder cells: () -> Cells) {
    self.columns = columns
    self.cells = cells()
  }

  public var body: some View {
    EqualRows(columns: typeSize.isAccessibilitySize ? 1 : columns, spacing: Tokens.Space.s) { cells }
  }
}

/// Places its views in rows of `columns` (nil: all in one), each as wide as the others and as tall as
/// the tallest of its row.
struct EqualRows: Layout {
  let columns: Int?
  let spacing: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard !subviews.isEmpty else { return .zero }
    let across = across(subviews)
    let widest = subviews.map { $0.sizeThatFits(.unspecified).width }.max() ?? 0
    let width = proposal.width ?? widest * CGFloat(across) + spacing * CGFloat(across - 1)
    let rows = heights(subviews, across: across, cell: Self.cell(width, across: across, spacing: spacing))
    return CGSize(width: width, height: rows.reduce(0, +) + spacing * CGFloat(rows.count - 1))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    guard !subviews.isEmpty else { return }
    let across = across(subviews)
    let cell = Self.cell(bounds.width, across: across, spacing: spacing)
    var top = bounds.minY
    for (row, height) in heights(subviews, across: across, cell: cell).enumerated() {
      for (column, view) in subviews.dropFirst(row * across).prefix(across).enumerated() {
        view.place(at: CGPoint(x: bounds.minX + CGFloat(column) * (cell + spacing), y: top),
          proposal: ProposedViewSize(width: cell, height: height))
      }
      top += height + spacing
    }
  }

  private func across(_ subviews: Subviews) -> Int { max(columns ?? subviews.count, 1) }

  private func heights(_ subviews: Subviews, across: Int, cell: CGFloat) -> [CGFloat] {
    Self.rowHeights(subviews.map { $0.sizeThatFits(ProposedViewSize(width: cell, height: nil)).height }, across: across)
  }

  /// The width of one of `across` cells with `spacing` between them.
  static func cell(_ width: CGFloat, across: Int, spacing: CGFloat) -> CGFloat {
    max((width - spacing * CGFloat(across - 1)) / CGFloat(across), 0)
  }

  /// The tallest of each row of `across`, from the cells' own heights in their order.
  static func rowHeights(_ heights: [CGFloat], across: Int) -> [CGFloat] {
    stride(from: 0, to: heights.count, by: across).map { heights[$0..<min($0 + across, heights.count)].max() ?? 0 }
  }
}
