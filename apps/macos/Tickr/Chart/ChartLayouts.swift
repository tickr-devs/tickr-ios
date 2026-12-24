import SwiftUI
import TickrDesign

/// The price pane over the study panes (mockup v103): each study pane is a fixed
/// `Chart.studyPaneHeight`; the price pane fills what they leave, clamped to
/// `Chart.priceMinHeight`…`Chart.priceMaxHeight`; the bottom pane (the price pane when there is
/// no study) also holds the time axis's labels, `Chart.timeAxisHeight` more. The stack asks for
/// exactly the panes' sum, so the chart's card holds it whole: nothing is clipped and nothing
/// scrolls inside it.
///
/// Before, every study pane asked for up to 96 points and at least 56 and the price pane at least
/// 240, and the stack answered at least their sum whatever height it was offered: with the
/// volume and four indicator panes on (240 + 5 × 56 = 520) it overflowed the card by 26 points,
/// which clipped the time axis.
///
/// On the whole screen (`fills`) the stack takes the height it is offered: the price pane has no
/// largest height, and no least one either, since nothing scrolls there: with every study on, a
/// short screen gives it less, never the row under the chart.
struct PaneStack: Layout {
  var fills = false

  /// The price pane's height when the stack is offered `available` points with `studies` study
  /// panes under it.
  static func priceHeight(available: CGFloat, studies: Int, fills: Bool = false) -> CGFloat {
    let rest = available - CGFloat(studies) * Tokens.Chart.studyPaneHeight - Tokens.Chart.timeAxisHeight
    if fills { return max(rest, Tokens.Chart.studyPaneHeight) }
    return min(max(rest, Tokens.Chart.priceMinHeight), Tokens.Chart.priceMaxHeight)
  }

  /// The stack's whole height: the price pane, the study panes and the time axis.
  static func height(available: CGFloat?, studies: Int, fills: Bool = false) -> CGFloat {
    // Without an offer there is nothing to fill: the usual largest height.
    let offered = available?.isFinite == true
    let price = priceHeight(available: available ?? .infinity, studies: studies, fills: fills && offered)
    return price + CGFloat(studies) * Tokens.Chart.studyPaneHeight + Tokens.Chart.timeAxisHeight
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let studies = max(subviews.count - 1, 0)
    return CGSize(width: proposal.width ?? 0, height: Self.height(available: proposal.height, studies: studies, fills: fills))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let studies = max(subviews.count - 1, 0)
    let price = Self.priceHeight(available: bounds.height, studies: studies, fills: fills)
    var y = bounds.minY
    for (index, view) in subviews.enumerated() {
      let pane = index == 0 ? price : Tokens.Chart.studyPaneHeight
      let height = pane + (index == subviews.count - 1 ? Tokens.Chart.timeAxisHeight : 0)
      view.place(at: CGPoint(x: bounds.minX, y: y), proposal: ProposedViewSize(width: bounds.width, height: height))
      y += height
    }
  }
}

extension EnvironmentValues {
  /// The chart fills the whole screen, and what opens it there and closes it; nil where the
  /// screen has no whole-screen chart (the Mac).
  @Entry var fullChart: Binding<Bool>?
  /// Width the system's window buttons take in the top leading corner of an iPad window, in
  /// points (zero without them): the whole-screen chart has no bar that keeps clear of them.
  @Entry var windowButtonsWidth: CGFloat = .zero
}
