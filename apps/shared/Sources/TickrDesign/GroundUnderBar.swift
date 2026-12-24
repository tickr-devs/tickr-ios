import SwiftUI

public extension View {
  /// Under a bar without a background of its own (Home's wordmark, a status bar with no bar under
  /// it): once the page is scrolled, the screen's ground stands behind the bar and the content fades
  /// out just below it. The system's soft scroll edge alone let large figures show through the
  /// wordmark. Apply it on the scroll view, over `TickrBackground`.
  func groundUnderBar(_ on: Bool = true) -> some View {
    modifier(GroundUnderBar(on: on))
  }
}

struct GroundUnderBar: ViewModifier {
  /// How far below the bar the content is back in full, in points.
  nonisolated static let fade: CGFloat = 32

  let on: Bool
  /// How much of the ground shows (`coverage`). It changes only while the page passes its first
  /// points, so a longer scroll draws nothing here again.
  @State private var shown: CGFloat = 0

  /// The ground's opacity: none at rest and while the page is pulled down to refresh, so nothing
  /// covers its first line, then growing with the scroll to the whole at `fade` points.
  nonisolated static func coverage(offset: CGFloat, insetTop: CGFloat) -> CGFloat {
    min(max((offset + insetTop) / fade, 0), 1)
  }

  func body(content: Content) -> some View {
    content
      .onScrollGeometryChange(for: CGFloat.self) {
        Self.coverage(offset: $0.contentOffset.y, insetTop: $0.contentInsets.top)
      } action: { shown = $1 }
      .overlay {
        if on && shown > 0 {
          // The very ground the screen stands on, so its glows go on without a seam.
          TickrBackground()
            .mask {
              GeometryReader { room in
                VStack(spacing: 0) {
                  Color.black
                    .frame(height: room.safeAreaInsets.top)
                  LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: Self.fade)
                }
                .ignoresSafeArea(.container, edges: .all)
              }
            }
            .opacity(shown)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
  }
}
