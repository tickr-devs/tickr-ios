import SwiftUI

/// Where the scroll chevron stands. On the iPhone and iPad, with `strip`, in an opaque strip of
/// its own under the content: the content ends above it and no line of text is ever under the
/// chevron. The strip is there while the content scrolls at all, and only the chevron in it comes
/// and goes with more below: a strip that left at the end would give the content its height back,
/// move the end and bring the strip back. Otherwise, and on the Mac (whose bottom fade clears the
/// content under it), on the bottom edge over the content. With `atSide` (a screen on an iPhone in
/// landscape) in the empty margin on the right, level with the tab bar: the content keeps the whole
/// height and the chevron covers none of it.
struct ChevronPlace<Chevron: View>: ViewModifier {
  let strip: Bool
  let atSide: Bool
  @ViewBuilder let chevron: Chevron
  @Environment(\.scrollStripFill) private var fill

  func body(content: Content) -> some View {
    // One structure whatever `strip` is: a branch between two would rebuild the scroll view, and
    // lose its position, each time the strip comes or goes.
    content
      #if os(iOS)
      .safeAreaInset(edge: .bottom, spacing: .zero) {
        if strip {
          chevron
            .frame(maxWidth: .infinity, minHeight: Tokens.Scroll.stripHeight)
            .background(fill)
            .overlay(alignment: .top) {
              Rectangle()
                .fill(Palette.separator)
                .frame(height: Tokens.Stroke.hairline)
            }
        }
      }
      #endif
      .overlay(alignment: .bottom) {
        if !onStrip && !atSide {
          chevron.padding(.bottom, Tokens.Space.s)
        }
      }
      #if os(iOS)
      .overlay {
        if atSide {
          GeometryReader { room in
            chevron
              // Never nearer to the screen's edge than this, on a phone without a side inset too.
              .padding(.horizontal, Tokens.Space.s)
              .frame(minWidth: room.safeAreaInsets.trailing + Tokens.Space.l)
              .frame(height: Tokens.Scroll.sideSlotHeight)
              .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
              // Down to the screen's edges: the insets hold the tab bar's room and the margin itself.
              .ignoresSafeArea(.container, edges: [.bottom, .trailing])
          }
        }
      }
      #endif
  }

  /// Whether the chevron is in the strip (only ever on the iPhone and iPad).
  private var onStrip: Bool {
    #if os(iOS)
    strip
    #else
    false
    #endif
  }
}
