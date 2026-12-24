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
  static let fade: CGFloat = 32

  let on: Bool
  @State private var scrolled = false

  /// Whether any of the page is under the bar: at rest, and while it is pulled down to refresh,
  /// nothing covers its first line.
  nonisolated static func scrolled(offset: CGFloat, insetTop: CGFloat) -> Bool {
    offset + insetTop > Tokens.Scroll.edgeTolerance
  }

  func body(content: Content) -> some View {
    content
      .onScrollGeometryChange(for: Bool.self) {
        Self.scrolled(offset: $0.contentOffset.y, insetTop: $0.contentInsets.top)
      } action: { scrolled = $1 }
      .overlay {
        if on && scrolled {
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
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
      }
  }
}
