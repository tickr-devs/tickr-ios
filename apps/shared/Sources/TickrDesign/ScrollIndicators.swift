import SwiftUI
import TickrKit

// MARK: - scroll indicators

public extension View {
  /// Hides the scroll indicators of the scroll view, table, list, form or scrolling chart it is
  /// applied to (no scroll bars anywhere, on the Mac or
  /// the phone). `.never` also overrides the Mac's "Always show scroll bars" and the scroll bars
  /// a connected mouse brings. Set on a scene's root it reaches only part of the window: on the
  /// Mac the screens' scroll views still showed bars (Overview, Trades, 2026-11-19), so every
  /// scroll applies it itself (`scrollEdgeHints()` and `scrollEdgeFades()` do), and the
  /// `scrollbars` rule of `check_swift_rules.py` checks each one.
  func withoutScrollIndicators() -> some View {
    scrollIndicators(.never, axes: [.horizontal, .vertical])
  }

  /// What stands in for the hidden indicators on a vertical scroll view, list or form
  /// (variant B of the mockups): an edge with more content beyond it fades the
  /// content out, and while more is below, a small capsule with a down chevron sits on the bottom
  /// edge; a click or tap on it scrolls a page. At the top and the end the hints go away.
  /// Apply it on the scroll view itself (it reads that view's geometry and position).
  /// `largeTitle`: the scroll view sits under a large navigation title, which the system draws in
  /// the scroll view's top inset: the fade then starts at the top of that inset, so the title
  /// shows and content scrolled up under it is not cut off at the frame.
  func scrollEdgeHints(largeTitle: Bool = false) -> some View {
    modifier(ScrollEdgeHints(external: nil, pages: true, largeTitle: largeTitle))
  }

  /// `scrollEdgeHints()` for a `Form` or `List`: the edge fades only, no chevron. A scroll
  /// position cannot move a form (checked on the iPhone simulator, 2026-11-18: neither
  /// `scrollTo(y:)` nor `scrollTo(edge:)` moves it), and a chevron that does nothing on a tap is
  /// a control that lies.
  func scrollEdgeFades(largeTitle: Bool = false) -> some View {
    modifier(ScrollEdgeHints(external: nil, pages: false, largeTitle: largeTitle))
  }

  /// `scrollEdgeHints()` for a scroll view whose position the screen also drives (a pane that
  /// goes back to the top when another tab is picked): the hints scroll through the same binding.
  func scrollEdgeHints(position: Binding<ScrollPosition>) -> some View {
    modifier(ScrollEdgeHints(external: position, pages: true, largeTitle: false))
  }
}

/// Which edges of a scroll view have more content beyond them, and the insets (a bar drawn over
/// the content, as the phone's tab bar) the hints keep clear of.
struct ScrollEdges: Equatable {
  var above = false
  var below = false
  var insetTop: CGFloat = 0
  var insetBottom: CGFloat = 0

  init() {}

  /// `containerSize` is the visible height between the insets (measured on iPhone 18 Pro: an
  /// 874 pt screen, insets 62 and 96, container 716), and the content's top sits at
  /// `-insets.top` while scrolled to the top.
  init(_ geometry: ScrollGeometry) {
    let tolerance = Tokens.Scroll.edgeTolerance
    insetTop = geometry.contentInsets.top
    insetBottom = geometry.contentInsets.bottom
    let shownTop = geometry.contentOffset.y + insetTop
    above = shownTop > tolerance
    below = geometry.contentSize.height - shownTop - geometry.containerSize.height > tolerance
  }

  /// Whether the scroll view should follow its end down: it was scrolled to the end, and the end
  /// moved away while nobody scrolled, because content grew under it (at the
  /// bottom of Positions the chevron came back when the first bars widened the tiles; measured on
  /// the simulator, +51 pt below with the offset unchanged). A person scrolling up from the end
  /// is not followed: the scroll is not idle then.
  static func keepsEnd(old: ScrollEdges, new: ScrollEdges, idle: Bool) -> Bool {
    idle && old.above && !old.below && new.below
  }
}

/// Where the chevron takes the scroll view next: one more page, or the very bottom.
enum ScrollStep: Equatable {
  /// The scroll position's y (0 = the content's top at the top of the visible area).
  case offset(CGFloat)
  /// The end of the content: what is left is no more than a page.
  case bottom
}

/// Where the next page starts: kept out of view state, so following the scroll every frame
/// redraws nothing. Measured like `ScrollEdges`, from the content's top shown below the top
/// inset, because that is how a scroll position's y counts (with the phone's
/// 62 pt top inset counted in, the last tap stopped that much short of the end, the chevron
/// stayed, and the next tap did nothing).
@MainActor final class ScrollPage {
  /// How far the content's top is above the visible area's top.
  var shown: CGFloat = 0
  /// The visible height between the insets.
  var visible: CGFloat = 0
  /// The largest `shown`: the content's end at the visible area's bottom.
  var end: CGFloat = 0

  func follow(_ geometry: ScrollGeometry) {
    follow(offset: geometry.contentOffset.y, insetTop: geometry.contentInsets.top,
      content: geometry.contentSize.height, container: geometry.containerSize.height)
  }

  func follow(offset: CGFloat, insetTop: CGFloat, content: CGFloat, container: CGFloat) {
    shown = offset + insetTop
    visible = container
    end = content - container
  }

  /// One page further down; when no more than a page is left (or a page would leave less than
  /// the edge tolerance, which a scroll position may not move by), the bottom itself, so a tap
  /// always ends with the end in view and the chevron gone.
  var next: ScrollStep {
    let target = shown + visible * Tokens.Scroll.pageShare
    return target >= end - Tokens.Scroll.edgeTolerance ? .bottom : .offset(target)
  }
}

struct ScrollEdgeHints: ViewModifier {
  let external: Binding<ScrollPosition>?
  /// Whether the chevron shows (it pages the scroll view down).
  let pages: Bool
  /// Whether a large navigation title sits in the scroll view's top inset (`scrollEdgeHints`).
  let largeTitle: Bool
  @State private var own = ScrollPosition(edge: .top)
  @State private var edges = ScrollEdges()
  @State private var page = ScrollPage()
  /// Whether nobody is scrolling it (no finger, no fling, no animated scroll).
  @State private var idle = true
  /// The sheet this scroll view fills, when it is as tall as its content (`sheetFitsContent()`).
  @Environment(SheetFitting.self) private var sheet: SheetFitting?
  /// The sheet height this scroll view last needed, told to the sheet again when its page shows
  /// again (back from a page pushed inside the sheet, which told the sheet its own).
  @State private var needed: CGFloat?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private var position: Binding<ScrollPosition> { external ?? $own }
  private var motion: Animation? { reduceMotion ? nil : .easeOut(duration: Tokens.Scroll.fadeSeconds) }

  func body(content: Content) -> some View {
    content
      .withoutScrollIndicators()
      .scrollPosition(position)
      .onScrollPhaseChange { _, phase in idle = phase == .idle }
      .onScrollGeometryChange(for: ScrollEdges.self) { ScrollEdges($0) } action: { old, new in
        // A form or list cannot be moved by a scroll position (`scrollEdgeFades()`): it only fades.
        if pages && ScrollEdges.keepsEnd(old: old, new: new, idle: idle) {
          // At the end before the content grew: stays at the end, and the chevron stays away.
          position.wrappedValue.scrollTo(edge: .bottom)
        } else {
          edges = new
        }
      }
      .onScrollGeometryChange(for: ScrollGeometry.self) { $0 } action: { _, new in
        page.follow(new)
      }
      // In a sheet as tall as its content: the sheet around this scroll view, read with the
      // scroll view's own height in one pass, and the content's height (`SheetFitting`).
      .onGeometryChange(for: CGFloat?.self) { proxy in
        proxy.bounds(of: .named(SheetHeight.space)).flatMap {
          SheetHeight.chrome(sheet: $0.height, scroll: proxy.size.height)
        }
      } action: { chrome in
        guard let sheet, let chrome else { return }
        sheet.chrome = chrome
        needed = sheet.needed
      }
      // The content with the top inset a sheet's own navigation bar puts over it (70 pt on a
      // 6.3-inch iPhone): the bar is not part of the sheet area the chrome is read from. The
      // bottom inset is the home indicator's, which a detent's height leaves out.
      .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height + $0.contentInsets.top } action: { _, new in
        guard let sheet else { return }
        sheet.content = new
        needed = sheet.needed
      }
      .onAppear {
        // Back on this page: its height as it was, until its own scroll view measures again.
        if let sheet, let needed {
          sheet.needed = needed
          sheet.content = nil
        }
      }
      // The scroll view's frame stops at the insets while its content runs on under the bars.
      // At the bottom the mask reaches under the bar by the bottom inset, so content there shows
      // as before unless more is beyond. At the top it stops at the frame, so content under the
      // top bar is always hidden and the fade starts right under the bar: any part of a mask above
      // the frame (by ignoring the safe area, or by a negative top padding, even a constant one)
      // made SwiftUI add the bar's height to the scroll view's top safe area again each time a
      // bounce came to rest under an inline bar (Home: 116, 232, 348 pt on the iPhone 17 Pro
      // simulator), which pushed the content down. Under a large title the mask does reach up by
      // the top inset: the system draws that title inside the inset, and a mask stopping at the
      // frame cut it in half at rest and hid it with every card scrolled under it.
      .mask {
        fadeMask
          .padding(.top, largeTitle ? -edges.insetTop : 0)
          .padding(.bottom, -edges.insetBottom)
          .animation(motion, value: edges)
      }
      .overlay(alignment: .bottom) {
        if pages && edges.below {
          chevron
            .padding(.bottom, Tokens.Space.s)
            .transition(.opacity)
        }
      }
      .animation(motion, value: edges.below)
  }

  /// Opaque where the content shows, fading to clear over `Tokens.Scroll.fade` at an edge with
  /// more beyond it; past the bottom edge (under the tab bar) the content is hidden while more is
  /// there. The top starts at the frame (`body`).
  private var fadeMask: some View {
    VStack(spacing: 0) {
      LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom)
        .frame(height: edges.above ? Tokens.Scroll.fade : 0)
      Color.black
      LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
        .frame(height: edges.below ? Tokens.Scroll.fade : 0)
      Color.clear.frame(height: edges.below ? edges.insetBottom : 0)
    }
  }

  private var chevron: some View {
    Button {
      withAnimation(reduceMotion ? nil : Tokens.Motion.standard) {
        switch page.next {
        case .offset(let y): position.wrappedValue.scrollTo(y: y)
        case .bottom: position.wrappedValue.scrollTo(edge: .bottom)
        }
      }
    } label: {
      Image(systemName: Symbols.scrollMore)
        .font(Tokens.Scroll.chevronFont)
        .foregroundStyle(Palette.textTertiary)
        .frame(width: Tokens.Scroll.capsuleWidth, height: Tokens.Scroll.capsuleHeight)
        .background(Palette.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin))
        .shadow(color: Palette.shadow.opacity(Tokens.Opacity.faint), radius: Tokens.Size.shadowRadius,
          y: Tokens.Space.xxs)
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(ScrollText.more))
    .hint(ScrollText.more)
  }
}
