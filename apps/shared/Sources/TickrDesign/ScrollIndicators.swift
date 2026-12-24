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

  /// What stands in for the hidden indicators on a vertical scroll view, list or form: on the
  /// iPhone and iPad the system's soft scroll edge under the bars, on the Mac a fade at an edge
  /// with more content beyond it; and while more is below, a small capsule with a down chevron
  /// at the bottom (on the iPhone and iPad in a strip of its own under the content, on the Mac on
  /// the faded edge), which scrolls a page on a click or tap. At the end the chevron goes away.
  /// Apply it on the scroll view itself (it reads that view's geometry and position).
  func scrollEdgeHints() -> some View {
    modifier(ScrollEdgeHints(external: nil, pages: true))
  }

  /// `scrollEdgeHints()` for a `Form` or `List`: the edge fades only, no chevron. A scroll
  /// position cannot move a form (checked on the iPhone simulator, 2026-11-18: neither
  /// `scrollTo(y:)` nor `scrollTo(edge:)` moves it), and a chevron that does nothing on a tap is
  /// a control that lies.
  func scrollEdgeFades() -> some View {
    modifier(ScrollEdgeHints(external: nil, pages: false))
  }

  /// `scrollEdgeHints()` for a scroll view whose position the screen also drives (a pane that
  /// goes back to the top when another tab is picked): the hints scroll through the same binding.
  func scrollEdgeHints(position: Binding<ScrollPosition>) -> some View {
    modifier(ScrollEdgeHints(external: position, pages: true))
  }

  /// `scrollEdgeHints()` with the chevron on the bottom edge over the content even on the iPhone
  /// and iPad (`strip` false): for a screen fitted to the visible height, which keeps room for it
  /// under its content and cannot give up a strip's height (the landscape chart).
  func scrollEdgeHints(strip: Bool) -> some View {
    modifier(ScrollEdgeHints(external: nil, pages: true, strip: strip))
  }

  /// The fill of the strip that holds the scroll chevron under the content on the iPhone and iPad
  /// (`scrollEdgeHints()`): the ground the scroll view stands on, so the strip reads as part of
  /// it. The screens' ground by default; a sheet or panel on the surface says so.
  func scrollStripFill(_ fill: Color) -> some View {
    environment(\.scrollStripFill, fill)
  }

  /// A sheet or popover on the surface: its background, and the same ground for the chevron's
  /// strip of every scroll view in it, so no panel on the surface can show a strip of the
  /// screens' ground. The apps present on the surface only through this (`sheets` rule of
  /// `check_swift_rules.py`).
  func presentationSurface() -> some View {
    presentationBackground(Palette.surface)
      .scrollStripFill(Palette.surface)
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

  /// Whether the chevron stands in a strip of its own under the content (`strip`, on the iPhone
  /// and iPad, for a scroll view with the chevron, `pages`): while the content scrolls at all,
  /// not only while more is below. A strip that left at the end would give the content its
  /// height back, move the end and bring the strip back.
  ///
  /// Where the whole content would fit without it (`fits`), not at all: the strip takes height from
  /// the scroll view, so there `above` and `below` answer to the strip itself, and one shown for a
  /// moment, while a sheet moves or a card is still taller, would keep itself there.
  func showsStrip(pages: Bool, strip: Bool, fits: Bool = false) -> Bool {
    strip && pages && !fits && (above || below)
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
  /// The whole content's height with the top inset over it, as the sheet counts it
  /// (`SheetFitting.content`), and the height of the scroll view with the chevron's strip under it:
  /// neither changes when the strip comes or goes.
  var content: CGFloat = 0
  var room: CGFloat = 0

  /// The bottom inset, and the part of it that the bars around the scroll view take: the rest is the
  /// chevron's strip while there is one.
  var insetBottom: CGFloat = 0
  var outer: CGFloat = 0

  /// Whether the whole content fits the scroll view when no strip stands under it: in a sheet, whose
  /// height follows its content, by the sheet's own measure.
  func fits(inSheet: Bool, stripHeight: CGFloat = ScrollPage.stripHeight) -> Bool {
    if inSheet { return content <= room + Tokens.Scroll.edgeTolerance }
    let strip = min(stripHeight, max(0, insetBottom - outer))
    return end <= strip + Tokens.Scroll.edgeTolerance
  }

  /// The strip's height; the Mac has none.
  #if os(iOS)
  static let stripHeight = Tokens.Scroll.stripHeight
  #else
  static let stripHeight: CGFloat = 0
  #endif

  func follow(_ geometry: ScrollGeometry) {
    follow(offset: geometry.contentOffset.y, insetTop: geometry.contentInsets.top,
      content: geometry.contentSize.height, container: geometry.containerSize.height,
      insetBottom: geometry.contentInsets.bottom)
  }

  func follow(offset: CGFloat, insetTop: CGFloat, content: CGFloat, container: CGFloat, insetBottom: CGFloat = 0) {
    shown = offset + insetTop
    visible = container
    end = content - container
    self.content = content + insetTop
    self.insetBottom = insetBottom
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
  /// On the iPhone and iPad, whether the chevron stands in a strip of its own under the content
  /// (`ChevronPlace`) rather than on the bottom edge over it.
  var strip = true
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
  /// Whether the whole content fits this scroll view without the chevron's strip (`ScrollPage.fits`).
  @State private var fits = false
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
        fits = page.fits(inSheet: sheet != nil)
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
      .modifier(EdgeFade(edges: edges, motion: motion))
      .modifier(ChevronPlace(strip: edges.showsStrip(pages: pages, strip: strip, fits: fits)) {
        if pages { chevronSlot }
      })
      // In a sheet as tall as its content: the sheet around this scroll view, read with the
      // scroll view's own height in one pass (`SheetFitting`). Read outside the chevron's strip:
      // with the strip counted as chrome the sheet grew by it, the content then fitted, the strip
      // left, the sheet shrank, the content ran over for a moment and the strip came back, so an
      // open sheet jumped between two heights without end.
      .onGeometryChange(for: SheetRoom.self) { proxy in
        SheetRoom(scroll: proxy.size.height, sheet: proxy.bounds(of: .named(SheetHeight.space))?.height,
          bottom: proxy.safeAreaInsets.bottom)
      } action: { room in
        page.room = room.scroll
        page.outer = room.bottom
        fits = page.fits(inSheet: sheet != nil)
        guard let sheet, let height = room.sheet,
          let chrome = SheetHeight.chrome(sheet: height, scroll: room.scroll)
        else { return }
        sheet.chrome = chrome
        needed = sheet.needed
      }
  }

  /// The chevron while more is below, fading in and out. Only the chevron animates when the end
  /// is reached or left: an animation on the whole scroll view would carry along any other change
  /// in that update.
  private var chevronSlot: some View {
    ZStack {
      if edges.below {
        chevron
          .transition(.opacity)
      }
    }
    .animation(motion, value: edges.below)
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
        // The capsule casts the shadow: on the whole label the arrow would cast one too.
        .background(Capsule().fill(Palette.surface)
          .shadow(color: Palette.shadow.opacity(Tokens.Opacity.faint), radius: Tokens.Size.shadowRadius,
            y: Tokens.Space.xxs))
        .overlay(Capsule().strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin))
        .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(ScrollText.more))
    .hint(ScrollText.more)
  }
}

/// The edges of a scroll view with more beyond them, shown on the content.
private struct EdgeFade: ViewModifier {
  let edges: ScrollEdges
  let motion: Animation?

  func body(content: Content) -> some View {
    content
      #if os(iOS)
      // The system's soft scroll edge under the navigation bar and the tab bar (a `safeAreaBar`):
      // drawn by the system at the display's rate, never over a large title. A mask over the
      // whole scroll view rendered all of its content offscreen on every frame of a scroll, and
      // its height changes at the ends ran as a band across the screen.
      .scrollEdgeEffectStyle(.soft, for: .vertical)
      #else
      // The content fades at an edge with more beyond it. The fades keep their height and only
      // their colour changes, so reaching an end lays nothing out again. At the bottom the mask
      // reaches under a bar by the bottom inset. The top stops at the frame: any part of a mask
      // above the frame made SwiftUI add a bar's height to the top safe area again.
      .mask {
        fadeMask
          .padding(.bottom, -edges.insetBottom)
          .animation(motion, value: edges)
      }
      #endif
  }

  #if os(macOS)
  /// Opaque where the content shows; at an edge with more beyond it, clear at the edge and
  /// opaque `Tokens.Scroll.fade` in. Only the gradients' colours follow the edges.
  private var fadeMask: some View {
    VStack(spacing: 0) {
      LinearGradient(colors: [edges.above ? .clear : .black, .black], startPoint: .top, endPoint: .bottom)
        .frame(height: Tokens.Scroll.fade)
      Color.black
      LinearGradient(colors: [.black, edges.below ? .clear : .black], startPoint: .top, endPoint: .bottom)
        .frame(height: Tokens.Scroll.fade)
    }
  }
  #endif
}

extension EnvironmentValues {
  /// See `scrollStripFill(_:)`.
  @Entry var scrollStripFill: Color = Palette.background
}

/// Where the scroll chevron stands. On the iPhone and iPad, with `strip`, in an opaque strip of
/// its own under the content: the content ends above it and no line of text is ever under the
/// chevron. The strip is there while the content scrolls at all, and only the chevron in it comes
/// and goes with more below: a strip that left at the end would give the content its height back,
/// move the end and bring the strip back. Otherwise, and on the Mac (whose bottom fade clears the
/// content under it), on the bottom edge over the content.
private struct ChevronPlace<Chevron: View>: ViewModifier {
  let strip: Bool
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
        if !onStrip {
          chevron.padding(.bottom, Tokens.Space.s)
        }
      }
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
