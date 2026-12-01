import SwiftUI
import TickrDesign

/// The width the title bar needs to show everything whole: the sidebar at its widest and the
/// right-hand group (`DayStepper`), with AppKit's toolbar spacing. The title bar has no title text.
///
/// Rule: no text in the title bar is cut with "…" or moved into the toolbar's
/// "»" overflow menu, so the window is never narrower than this (`TickrMacApp.leastWidth`).
/// Every part is a text width measured with the font it is drawn in, or a fixed constant: none
/// depends on the window's size, so nothing is read back from a layout pass and the minimum never
/// moves during a resize. It follows the shown day's text, so it changes only when that does.
enum TitleBarWidth {
  /// AppKit's toolbar geometry in the compact unified title bar, in points, read with
  /// Accessibility on macOS 27 (2026-11-16, 1440-point window, sidebar at 260): an item group
  /// starts `edgeInset` after the screen column's leading edge (the sidebar's hairline) and ends
  /// `edgeInset` before the window's trailing edge; each SwiftUI item is `itemPadding` wider than
  /// its content on each side (a 571.5-point text in a 580-point group); two items keep at least
  /// `itemGap` between them, and a narrower window moved the right-hand group into the overflow
  /// menu (1376 points fit, 1375 overflowed).
  static let edgeInset: CGFloat = 4
  static let itemPadding: CGFloat = 4.25
  static let itemGap: CGFloat = 8

  /// The window width at which the right-hand group `groupWidth` wide fits beside the sidebar at
  /// its widest.
  static func need(groupWidth: CGFloat) -> CGFloat {
    RootView.sidebarMax + edgeInset + item(groupWidth) + edgeInset
  }

  /// A toolbar item's width around content `width` wide.
  static func item(_ width: CGFloat) -> CGFloat {
    width + itemPadding * CardArrangement.paddedEdges
  }

  /// The title-bar need for the shown data.
  @MainActor
  static func need(model: AppModel) -> CGFloat {
    need(groupWidth: DayStepper.width(
      today: String(localized: L10n.Common.today),
      demoDay: String(localized: L10n.Toolbar.dayDemo(DayText.day(model.today)))))
  }

  /// Where the toolbar's items start while the sidebar is hidden (the icon rail of a narrow
  /// window), in points: after the window buttons and the sidebar button, about 130 points in,
  /// with a margin.
  static let hiddenSidebarLead: CGFloat = 150

  /// The window width at which the title bar holds `tier` (`TitleBarFit`) whole, its toolbar
  /// starting `lead` points in: the connection status as text or as its dot.
  static func need(_ tier: TitleBarFit, lead: CGFloat) -> CGFloat {
    let status = tier.statusText ? ConnectionStatus.width : Tokens.Size.dot
    return lead + edgeInset + item(status) + edgeInset
  }

  /// The platform fonts the title bar's texts are drawn in (`Tokens.Typography` on the Mac).
  enum Fonts {
    /// `buttonCompact`: the title of Today.
    static var button: PlatformFont { PlatformFont.systemFont(ofSize: callout, weight: .semibold) }
    /// `dayStepper`: the shown day.
    static var day: PlatformFont { PlatformFont.monospacedSystemFont(ofSize: Tokens.Typography.dayStepperSize, weight: .regular) }
    private static var callout: CGFloat { PlatformFont.preferredFont(forTextStyle: .callout).pointSize }
  }
}
