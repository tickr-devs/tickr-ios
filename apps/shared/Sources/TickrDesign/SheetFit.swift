import SwiftUI

// MARK: - sheets as tall as their content

public extension View {
  /// A sheet as tall as its content: at half the screen the bot actions had to be scrolled. Apply it on the sheet's root, around a scroll view that carries
  /// `scrollEdgeHints()` or `scrollEdgeFades()`: the scroll view adds how far its content runs
  /// past its frame to the sheet's height (`SheetFitting`), and the sheet takes that height. Only
  /// when the content is taller than the screen does the sheet stop at full height and scroll, with the
  /// edge hints. On the Mac a sheet already takes its content's size, so this changes nothing there.
  func sheetFitsContent() -> some View {
    modifier(SheetFit())
  }

  /// Marks the sheet's area for its scroll view, inside a `NavigationStack` that a fitted sheet
  /// wraps: a coordinate space does not reach through the stack, so without this the scroll view
  /// could not read the sheet's height and the sheet stayed at the system's half height. Apply it
  /// on the stack's root view, which fills the sheet.
  func sheetFitArea() -> some View {
    coordinateSpace(.named(SheetHeight.space))
  }

  /// The head of a sheet or popover (its title, close button and search) as a bar over this scroll
  /// view: the rows dissolve under it. Stacked above the scroll view it cut the rows off on a straight
  /// line. The scroll view takes the whole sheet, so its content brings the side inset itself. In a
  /// fitted sheet the head counts as the scroll view's top inset, like a navigation bar.
  ///
  /// The head has a ground of its own, not the system's scroll edge: a sheet opened from inside a
  /// scroll view that already has such bars gets none, and the rows ran sharp behind the title.
  func sheetHead(@ViewBuilder _ head: () -> some View) -> some View {
    let bar = SheetHead(head: head())
    return sheetFitArea().safeAreaInset(edge: .top, spacing: .zero) { bar }
  }

  /// The button at the foot of a popover or sheet as a bar over this scroll view, `bottom` points over
  /// its edge, with a ground of its own as `sheetHead`: the rows dissolve over it.
  internal func sheetFoot(bottom: CGFloat = Tokens.Space.l, @ViewBuilder _ foot: () -> some View) -> some View {
    let bar = SheetFoot(foot: foot(), bottom: bottom)
    return safeAreaInset(edge: .bottom, spacing: .zero) { bar }
  }
}

/// A popover's page over its one button (`foot`). With height for both nothing scrolls; with less the
/// button stands as a bar and the page scrolls under it: scrolled together, the button lay below the
/// popover's edge with nothing to say so. When `shows` changes the page's end comes into view over the
/// button, also where the change itself made the page too tall.
struct FootedPage<Shown: Equatable, Page: View, Foot: View>: View {
  let shows: Shown
  @ViewBuilder let page: Page
  @ViewBuilder let foot: Foot
  @State private var place = ScrollPosition(edge: .top)

  var body: some View {
    ViewThatFits(in: .vertical) {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        page
        foot
      }
      .padding(Tokens.Space.l)
      ScrollView(.vertical) { page.padding([.horizontal, .top], Tokens.Space.l) }
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeHints()
        .scrollPosition($place)
        .sheetFoot { foot }
        // The ground of the foot.
        .background(Palette.surface)
    }
    // Outside the scroll view, which may appear only with this change.
    .onChange(of: shows) { withAnimation(Tokens.Motion.standard) { place.scrollTo(edge: .bottom) } }
  }
}

/// A popover's or sheet's foot under a gap that begins where the last row stands at the page's end. A
/// sheet as tall as its content counts it (`SheetFitting.foot`).
private struct SheetFoot<Foot: View>: View {
  let foot: Foot
  let bottom: CGFloat
  @Environment(SheetFitting.self) private var sheet: SheetFitting?
  /// Grows with the text, as the head's.
  @ScaledMetric(relativeTo: .body) private var gap = Tokens.Space.m

  var body: some View {
    foot
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, Tokens.Space.l)
      .padding(.bottom, bottom)
      .padding(.top, gap)
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { sheet?.foot = $0 }
      .background {
        VStack(spacing: .zero) {
          LinearGradient(colors: [Palette.surface.opacity(0), Palette.surface], startPoint: .top, endPoint: .bottom)
            .frame(height: gap)
          Palette.surface
        }
        // Also beside the home indicator, where the page showed under the button.
        .ignoresSafeArea(edges: .bottom)
      }
  }
}

/// A sheet's head over a gap that ends where the first row stands at rest.
private struct SheetHead<Head: View>: View {
  let head: Head
  /// The gap grows with the text: a row dissolves over it, and a row of large letters in the usual gap
  /// looked cut off.
  @ScaledMetric(relativeTo: .body) private var gap = Tokens.Space.m

  var body: some View {
    head
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding([.horizontal, .top], Tokens.Space.l)
      .padding(.bottom, gap)
      .background { ground }
  }

  /// The sheet's own surface behind the words, fading out over the gap under them.
  private var ground: some View {
    VStack(spacing: .zero) {
      Palette.surface
      LinearGradient(colors: [Palette.surface, Palette.surface.opacity(0)], startPoint: .top, endPoint: .bottom)
        .frame(height: gap)
    }
  }
}

/// The rows of a list that a fitted sheet may show, `count` of them. A lazy stack only guesses the
/// height of the rows it has not made, so the sheet took a height short of its last row and
/// scrolled with room to spare on the screen. A list that can fit is therefore built whole; one too
/// long for any screen, where the sheet stands at full height anyway, stays lazy. Which of the two
/// is chosen once, by the first count: a list that crossed the limit while open would otherwise be
/// built anew, closing its open rows and losing its place.
public struct FittedRows<Content: View>: View {
  /// Whether the rows are built whole; the first count's answer for the life of the view.
  @State private var whole: Bool
  private let spacing: CGFloat
  private let content: Content

  public init(count: Int, spacing: CGFloat, @ViewBuilder content: () -> Content) {
    _whole = State(initialValue: FittedRowsLimit.buildsWhole(count))
    self.spacing = spacing
    self.content = content()
  }

  public var body: some View {
    if whole {
      VStack(alignment: .leading, spacing: spacing) { content }
        // As wide as the lazy one.
        .frame(maxWidth: .infinity, alignment: .leading)
    } else {
      LazyVStack(alignment: .leading, spacing: spacing) { content }
    }
  }
}

enum FittedRowsLimit {
  /// The most rows built whole. A one-line row with its spacing takes about 30 points, so more
  /// than this are taller than the tallest iPhone and iPad screens (956 and 1376 points).
  static let whole = 50

  static func buildsWhole(_ count: Int) -> Bool { count <= whole }
}

/// What a fitted sheet and its scroll view tell each other: `SheetFit` hands it down the
/// environment and names the sheet's coordinate space. The height the sheet needs has three parts:
/// the scroll view's `ScrollEdgeHints` tells the chrome and the content, the bar at the foot
/// (`SheetFoot`) its own height, and the sheet takes their sum. An absolute height, so a page that
/// shows again (back from a page pushed inside the sheet) can tell it again as it was.
///
/// None of the parts depends on the sheet's current height, so a part measured before the sheet moved
/// and one measured after still add up to the same height. A sum of the sheet's height and the
/// scroll view's overflow, measured in separate callbacks, did not: while a sheet moved to its new
/// height, a new sheet height met an old overflow, asked for another height, and the sheet jumped
/// between two heights for about two seconds before it stopped at either.
@MainActor @Observable final class SheetFitting {
  /// The sheet's height around its scroll view (title, paddings, bars), in points: the sheet's
  /// height less the scroll view's, both read in one layout pass.
  @ObservationIgnored var chrome: CGFloat? { didSet { recount() } }
  /// The height of the shown page's scroll content, with the navigation bar over its top, in
  /// points.
  @ObservationIgnored var content: CGFloat? { didSet { recount() } }
  /// The height of the bar at the sheet's foot (`sheetFoot`), in points: the scroll view's content ends
  /// over it. 0 without one.
  @ObservationIgnored var foot: CGFloat = 0 { didSet { recount() } }
  /// The height the shown page needs, in points; nil until the chrome and the content are measured.
  var needed: CGFloat?

  private func recount() {
    if let height = SheetHeight.needed(chrome: chrome, content: content, foot: foot), height != needed { needed = height }
  }
}

/// The height a sheet needs: what it shows around its scroll view plus the scroll view's whole
/// content and the bar at its foot. A detent's height excludes the bottom safe area, as a view's own height does.
enum SheetHeight {
  /// The name of a fitted sheet's coordinate space, where its scroll view reads the sheet's height.
  static let space = "tickr.sheet-fit"

  static func needed(chrome: CGFloat?, content: CGFloat?, foot: CGFloat = 0) -> CGFloat? {
    guard let chrome, let content, content > 0 else { return nil }
    return (chrome + content + foot).rounded(.up)
  }

  /// What a sheet of `sheet` points shows around a scroll view of `scroll` points.
  static func chrome(sheet: CGFloat, scroll: CGFloat) -> CGFloat? {
    sheet > 0 ? sheet - scroll : nil
  }
}

/// The height of a scroll view and of the fitted sheet around it (nil outside one), read in one
/// layout pass.
struct SheetRoom: Equatable {
  let scroll: CGFloat
  let sheet: CGFloat?
}

struct SheetFit: ViewModifier {
  @State private var fitting = SheetFitting()
  #if os(iOS)
  @Environment(\.horizontalSizeClass) private var sizeClass
  #endif

  func body(content: Content) -> some View {
    #if os(iOS)
    content
      // A sheet has no tab bar: the bottom margin a tab's screen keeps for its bar (`tabRoot`)
      // reaches a sheet opened from outside that screen's scroll view (the day switch in the
      // navigation bar) through the environment. The scroll view's content then ran 16 pt past
      // what the sheet was fitted to, the chevron showed over the last row with nothing below it,
      // and the sheet was that much short.
      .contentMargins(.bottom, 0, for: .scrollContent)
      // The sheet's area for a scroll view that is not inside a `NavigationStack` (`sheetFitArea()`).
      .sheetFitArea()
      .environment(fitting)
      // Until the content is measured (the first layout, before the sheet is in view) the
      // system's half height; then the content's own. Taller than the screen, the system stops
      // it at full height.
      .presentationDetents([detent])
      // The grabber says a sheet can be dragged to another height: on the iPhone's bottom sheet.
      // An iPad's sheet floats at its own size with a close button, so it shows none (Apple HIG).
      .presentationDragIndicator(sizeClass == .regular ? .hidden : .visible)
    #else
    content
    #endif
  }

  #if os(iOS)
  private var detent: PresentationDetent {
    fitting.needed.map { .height($0) } ?? .medium
  }
  #endif
}
