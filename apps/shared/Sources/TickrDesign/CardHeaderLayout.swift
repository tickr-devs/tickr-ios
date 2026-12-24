import SwiftUI

/// A card's header: a title (first subview) and its controls (the rest), laid out as one control
/// centred on the title, at the row's trailing edge or `beside` the title. The title starts at
/// the top, so it keeps the card's inset from the card's top edge however tall the control is.
/// What the control reaches above the title lies in the card's padding; below, it may reach into
/// the card's spacing under the row (`reach`, the stack's own spacing), and what it reaches past
/// that counts in the row's height, so the content never sits under its touch target.
/// Beside the title the control keeps its ideal width and the title takes the rest, wrapping,
/// never cut. A control wider than half the row (a long state, a long Spanish tag) that does not
/// fit whole beside the whole title goes under the title instead, at the leading edge: squeezed
/// beside it, both broke their words letter by letter ("PASSE D", "EN-TORN O").
/// A control marked `cardControlYields()` (a line of facts, not a button) goes under the title
/// whenever it does not fit whole beside it, so it never squeezes the title.
/// Several controls (a note's icon and a state) stand in one row.
public struct CardHeaderLayout: Layout {
  let spacing: CGFloat
  let beside: Bool
  let reach: CGFloat

  public init(spacing: CGFloat = Tokens.Space.s, beside: Bool = false, reach: CGFloat = Tokens.Space.s) {
    self.spacing = spacing
    self.beside = beside
    self.reach = reach
  }

  private struct Sizes {
    var title: CGSize
    var control: CGSize
    var titleWidth: CGFloat?
    var controlWidth: CGFloat?
    /// The control stands under the title rather than beside it.
    var under = false
  }

  /// Whether a control of ideal width `controlIdeal` goes under a title of ideal width
  /// `titleIdeal` in a row `width` wide: when the two do not fit whole side by side and the
  /// control is wider than half the row or `yields` (`cardControlYields()`).
  public static func controlGoesUnder(
    width: CGFloat, titleIdeal: CGFloat, controlIdeal: CGFloat, spacing: CGFloat, yields: Bool = false
  ) -> Bool {
    (yields || controlIdeal > width / 2) && titleIdeal + spacing + controlIdeal > width
  }

  private func sizes(_ width: CGFloat?, _ subviews: Subviews) -> Sizes {
    guard subviews.count > 1 else {
      return Sizes(title: subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)) ?? .zero,
        control: .zero, titleWidth: width, controlWidth: nil)
    }
    let ideal = controls(nil, subviews)
    let titleIdeal = subviews[0].sizeThatFits(.unspecified).width
    if let width, Self.controlGoesUnder(
      width: width, titleIdeal: titleIdeal, controlIdeal: ideal.width, spacing: spacing,
      yields: subviews.dropFirst().contains { $0[CardControlYields.self] }) {
      let control = controls(width, subviews)
      let title = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
      return Sizes(title: title, control: control, titleWidth: width, controlWidth: width, under: true)
    }
    let controlWidth = ideal.width
    let control = controls(controlWidth, subviews)
    let titleWidth = width.map { max($0 - control.width - spacing, 0) }
    let title = subviews[0].sizeThatFits(ProposedViewSize(width: titleWidth, height: nil))
    return Sizes(title: title, control: control, titleWidth: titleWidth, controlWidth: controlWidth)
  }

  /// What each control is offered in a row `width` wide: its ideal width, and the last one what the
  /// others leave.
  private func offers(_ width: CGFloat?, _ subviews: Subviews) -> [CGFloat?] {
    let others = subviews.dropFirst().dropLast().map { $0.sizeThatFits(.unspecified).width }
    let taken = others.reduce(0) { $0 + $1 + spacing }
    return others + [width.map { max($0 - taken, 0) }]
  }

  /// The size of the controls' row in `width`; nil: their ideal size.
  private func controls(_ width: CGFloat?, _ subviews: Subviews) -> CGSize {
    let sizes = zip(subviews.dropFirst(), offers(width, subviews)).map { control, offer in
      control.sizeThatFits(ProposedViewSize(width: offer, height: nil))
    }
    return CGSize(width: sizes.map(\.width).reduce(0, +) + spacing * CGFloat(max(sizes.count - 1, 0)),
      height: sizes.map(\.height).max() ?? 0)
  }

  private func place(_ subviews: Subviews, at origin: CGPoint, width: CGFloat?, height: CGFloat) {
    var x = origin.x
    for (control, offer) in zip(subviews.dropFirst(), offers(width, subviews)) {
      let proposal = ProposedViewSize(width: offer, height: nil)
      let size = control.sizeThatFits(proposal)
      control.place(at: CGPoint(x: x, y: origin.y + (height - size.height) / 2), proposal: proposal)
      x += size.width + spacing
    }
  }

  public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let s = sizes(proposal.width, subviews)
    if s.under {
      return CGSize(width: proposal.width ?? max(s.title.width, s.control.width),
        height: s.title.height + spacing + s.control.height)
    }
    let below = (s.title.height + s.control.height) / 2
    let gap = s.control.width > 0 ? spacing : 0
    return CGSize(width: proposal.width ?? s.title.width + gap + s.control.width,
      height: max(s.title.height, below - reach))
  }

  public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let s = sizes(bounds.width, subviews)
    subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: s.titleWidth, height: nil))
    guard subviews.count > 1 else { return }
    if s.under {
      place(subviews, at: CGPoint(x: bounds.minX, y: bounds.minY + s.title.height + spacing),
        width: s.controlWidth, height: s.control.height)
      return
    }
    let x = beside ? bounds.minX + s.title.width + spacing : bounds.maxX - s.control.width
    let y = bounds.minY + (s.title.height - s.control.height) / 2
    place(subviews, at: CGPoint(x: x, y: y), width: s.controlWidth, height: s.control.height)
  }
}
