import Foundation

/// Texts of the window shell (title bar and sidebar) as the design boards word them.
extension L10n.Toolbar {
  /// The title bar's sidebar button.
  static var hideSidebar: LocalizedStringResource {
    LocalizedStringResource("toolbar.hideSidebar", defaultValue: "Hide Sidebar", bundle: L10n.bundle)
  }
  static var showSidebar: LocalizedStringResource {
    LocalizedStringResource("toolbar.showSidebar", defaultValue: "Show Sidebar", bundle: L10n.bundle)
  }
}
