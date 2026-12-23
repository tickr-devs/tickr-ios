import SwiftUI

// MARK: - sheets as tall as their content

public extension View {
  /// A sheet as tall as its content (the bot actions opened at half the screen,
  /// scrolled, and the scroll chevron sat on Cancel; "make the window a little bigger so all the
  /// content fits"). Apply it on the sheet's root, around a scroll view that carries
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
}

/// What a fitted sheet and its scroll view tell each other: `SheetFit` hands it down the
/// environment and names the sheet's coordinate space; the scroll view's `ScrollEdgeHints` tells
/// it the two parts of the height the sheet needs, and the sheet takes their sum. An absolute
/// height, so a page that shows again (back from a page pushed inside the sheet) can tell it again
/// as it was.
///
/// Neither part depends on the sheet's current height, so a part measured before the sheet moved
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
  /// The height the sheet has now, in points.
  @ObservationIgnored var height: CGFloat? { didSet { recheck() } }
  /// The height the shown page needs, in points; nil until both are measured.
  var needed: CGFloat? { didSet { recheck() } }
  /// Whether the sheet has the height its page needs, so nothing in it scrolls.
  private(set) var fits = false

  private func recount() {
    if let height = SheetHeight.needed(chrome: chrome, content: content), height != needed { needed = height }
  }

  private func recheck() {
    let now = SheetHeight.fits(height, needed: needed)
    if now != fits { fits = now }
  }
}

/// The height a sheet needs: what it shows around its scroll view plus the scroll view's whole
/// content. A detent's height excludes the bottom safe area, as a view's own height does.
enum SheetHeight {
  /// The name of a fitted sheet's coordinate space, where its scroll view reads the sheet's height.
  static let space = "tickr.sheet-fit"

  static func needed(chrome: CGFloat?, content: CGFloat?) -> CGFloat? {
    guard let chrome, let content, content > 0 else { return nil }
    return (chrome + content).rounded(.up)
  }

  /// Whether a sheet of `height` points shows all of a page that needs `needed`.
  static func fits(_ height: CGFloat?, needed: CGFloat?) -> Bool {
    guard let height, let needed else { return false }
    return height + Tokens.Scroll.edgeTolerance >= needed
  }

  /// What a sheet of `sheet` points shows around a scroll view of `scroll` points.
  static func chrome(sheet: CGFloat, scroll: CGFloat) -> CGFloat? {
    sheet > 0 ? sheet - scroll : nil
  }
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
