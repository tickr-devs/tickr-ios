import SwiftUI

public extension View {
  /// Draws the panes of a scrolling chart anew once their zoom has changed. Swift Charts places a
  /// window whose length changed at once in the content's old width: the pane then stands on another
  /// stretch than its scroll position says, without its time labels.
  /// - Parameters:
  ///   - zoom: The candles on screen; nil for the whole range.
  ///   - pinched: Fingers pinch the chart. The panes follow them and are drawn anew when they lift.
  ///   - eased: The change of zoom is animated with `Tokens.Motion.quick`: the panes ease first.
  ///   - before: Lets go of what a finger holds on the panes, whose lift the new ones never hear of.
  func drawnAnewAfterZoom(
    _ zoom: Double?, pinched: Bool, eased: Bool, before: @escaping @MainActor () -> Void
  ) -> some View {
    modifier(DrawnAnewAfterZoom(zoom: zoom, pinched: pinched, eased: eased, before: before))
  }
}

private struct DrawnAnewAfterZoom: ViewModifier {
  let zoom: Double?
  let pinched: Bool
  let eased: Bool
  let before: @MainActor () -> Void
  /// How many times the panes were drawn anew.
  @State private var drawn = 0
  /// Zooms outside a pinch since the panes were last drawn anew.
  @State private var steps = 0

  /// A step waits for its ease; another step or a pinch meanwhile takes over.
  private struct Wait: Equatable {
    let steps: Int
    let pinched: Bool
  }

  func body(content: Content) -> some View {
    content
      .id(drawn)
      .transition(.identity)
      .onChange(of: zoom) { if !pinched { steps += 1 } }
      .onChange(of: pinched) { _, pinched in if !pinched { drawAnew() } }
      .task(id: Wait(steps: steps, pinched: pinched)) {
        guard steps > 0, !pinched else { return }
        if eased { try? await Task.sleep(for: .seconds(Tokens.Motion.quickSeconds)) }
        guard !Task.isCancelled else { return }
        drawAnew()
      }
  }

  private func drawAnew() {
    before()
    steps = 0
    drawn += 1
  }
}
