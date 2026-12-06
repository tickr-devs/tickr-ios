import SwiftUI

// The tour's spotlight, the tip's arrow and where the tip stands (TourHost.swift).

/// The whole screen with a rounded hole over the lit target, filled even-odd; the hole moves
/// smoothly from one target to the next.
struct SpotlightShape: Shape {
  var hole: CGRect

  var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
    get { AnimatablePair(AnimatablePair(hole.minX, hole.minY), AnimatablePair(hole.width, hole.height)) }
    set {
      hole = CGRect(x: newValue.first.first, y: newValue.first.second,
        width: newValue.second.first, height: newValue.second.second)
    }
  }

  func path(in rect: CGRect) -> Path {
    var path = Path(rect)
    let radius = min(Tokens.Tour.spotRadius, hole.width / 2, hole.height / 2)
    path.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
    return path
  }
}

/// The tip's arrow: its two slanted sides, pointing up at a target above the tip or down at one
/// below it. Filled it closes over the tip's edge; stroked it draws only the slants.
struct TourArrow: Shape {
  let up: Bool

  func path(in rect: CGRect) -> Path {
    Path { path in
      let base = up ? rect.maxY : rect.minY
      path.move(to: CGPoint(x: rect.minX, y: base))
      path.addLine(to: CGPoint(x: rect.midX, y: up ? rect.minY : rect.maxY))
      path.addLine(to: CGPoint(x: rect.maxX, y: base))
    }
  }
}

/// Places the tip beside the lit target (below or above it, moved sideways to stay on screen,
/// never off its edges and never down to the bar), its arrow on the tip's edge facing the target;
/// with no target, the tip in the middle of the room above the bar. Subviews: the tip, then the
/// arrow if any.
struct TourTipPlacement: Layout {
  /// The lit area, in this layout's own space.
  let target: CGRect?
  /// The tip goes below the target (else above).
  let below: Bool
  /// The lowest the tip's bottom reaches, in this layout's own space: a margin above the bar.
  let floor: CGFloat

  /// The tip's width in a layer `width` wide: the design's, less the gap on each side.
  static func width(in width: CGFloat) -> CGFloat {
    min(Tokens.Tour.tipWidth, max(width - Tokens.Tour.gap - Tokens.Tour.gap, 0))
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    proposal.replacingUnspecifiedDimensions()
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    guard let tip = subviews.first else { return }
    let gap = Tokens.Tour.gap
    let width = Self.width(in: bounds.width)
    let size = tip.sizeThatFits(ProposedViewSize(width: width, height: nil))
    let bottom = min(bounds.maxY - gap, bounds.minY + floor)
    guard let target else {
      let middle = max((bounds.minY + bottom) / 2, bounds.minY + gap + size.height / 2)
      tip.place(at: CGPoint(x: bounds.midX, y: middle), anchor: .center, proposal: ProposedViewSize(size))
      return
    }
    let reach = gap + Tokens.Tour.arrowHeight
    let centred = bounds.minX + target.midX - size.width / 2
    let x = max(min(centred, bounds.maxX - gap - size.width), bounds.minX + gap)
    let wanted = below ? bounds.minY + target.maxY + reach : bounds.minY + target.minY - reach - size.height
    let y = max(min(wanted, bottom - size.height), bounds.minY + gap)
    tip.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
    guard subviews.count > 1 else { return }
    // The arrow points at the target's middle, kept clear of the tip's rounded corners; its base
    // overlaps the tip's border by a hairline so that no line shows across it.
    let inset = Tokens.Radius.large + Tokens.Tour.arrowWidth / 2
    let arrowX = max(min(bounds.minX + target.midX, x + size.width - inset), x + inset)
    let edge = below ? y + Tokens.Stroke.thin : y + size.height - Tokens.Stroke.thin
    subviews[1].place(at: CGPoint(x: arrowX, y: edge), anchor: below ? .bottom : .top,
      proposal: ProposedViewSize(width: Tokens.Tour.arrowWidth, height: Tokens.Tour.arrowHeight))
  }
}
