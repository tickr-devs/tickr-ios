import SwiftUI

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

  /// What stands in for the hidden indicators on a vertical scroll view, list or form: an edge with
  /// more content beyond it lets the content dissolve there, in the system's soft scroll edge, under
  /// a bar or at the bare edge. No arrow and no strip of its own: they took height from every screen
  /// and hid the content under the tab bar. Apply it on the scroll view itself (a sheet as tall as
  /// its content reads that view's geometry through it).
  func scrollEdgeHints() -> some View {
    modifier(ScrollEdgeHints())
  }

  /// `scrollEdgeHints()` for a `Form` or `List`.
  func scrollEdgeFades() -> some View {
    scrollEdgeHints()
  }

  /// The background of a sheet or popover on the surface. The apps present on the surface only
  /// through this (`sheets` rule of `check_swift_rules.py`).
  func presentationSurface() -> some View {
    presentationBackground(Palette.surface)
  }

  /// A sheet that holds cards of its own (the iPad's Settings): the screens' ground, as under the
  /// cards of a screen.
  func presentationGround() -> some View {
    presentationBackground(Palette.background)
  }
}

struct ScrollEdgeHints: ViewModifier {
  /// The sheet this scroll view fills, when it is as tall as its content (`sheetFitsContent()`).
  @Environment(SheetFitting.self) private var sheet: SheetFitting?
  /// The sheet height this scroll view last needed, told to the sheet again when its page shows
  /// again (back from a page pushed inside the sheet, which told the sheet its own).
  @State private var needed: CGFloat?

  func body(content: Content) -> some View {
    content
      .withoutScrollIndicators()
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
      .modifier(SoftEdges())
      // In a sheet as tall as its content: the sheet around this scroll view, read with the
      // scroll view's own height in one pass (`SheetFitting`).
      .onGeometryChange(for: SheetRoom.self) { proxy in
        SheetRoom(scroll: proxy.size.height, sheet: proxy.bounds(of: .named(SheetHeight.space))?.height)
      } action: { room in
        guard let sheet, let height = room.sheet,
          let chrome = SheetHeight.chrome(sheet: height, scroll: room.scroll)
        else { return }
        sheet.chrome = chrome
        needed = sheet.needed
      }
  }
}

/// The system's soft scroll edge: content dissolves where it goes on past an edge. Drawn by the
/// system at the display's rate, and no state follows the scroll: a mask over the whole scroll view
/// rendered all of its content offscreen on every frame.
private struct SoftEdges: ViewModifier {
  func body(content: Content) -> some View {
    content
      .scrollEdgeEffectStyle(.soft, for: .vertical)
      // The system draws the edge only where a bar stands (the navigation bar, the tab bar). A bar
      // without height gives a bare edge the same one and takes no room.
      .safeAreaBar(edge: .bottom, spacing: .zero) { Color.clear.frame(height: .zero) }
      #if os(macOS)
      .safeAreaBar(edge: .top, spacing: .zero) { Color.clear.frame(height: .zero) }
      #endif
  }
}
