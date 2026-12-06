import SwiftUI
import TickrDesign
import TickrKit

/// Builds Settings once, out of sight, so that its first showing is as quick as the ones after it.
/// The first time SwiftUI builds a screen it looks up the protocols of each of its view types,
/// scanning every conformance record of the app: for Settings that held the main thread about
/// half a second between the gear's tap (or the tour's Settings tip) and the push. The lookups are
/// kept for the process, so one build ahead of time takes them off the tap. SwiftUI builds a view
/// only in a window, so the copy stands beside the window's visible area for one layout and is
/// then taken out. It tells the tour nothing and starts no reads (`prewarming`).
@MainActor
enum SettingsPrewarm {
  /// Builds the copy in the app's key window; nothing when there is none.
  static func run(model: AppModel) {
    let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
    guard let window = windows.first(where: \.isKeyWindow) else { return }
    let host = UIHostingController(rootView: NavigationStack { SettingsView().pushedScreen() }
      .environment(model)
      .environment(\.prewarming, true))
    host.view.frame = window.bounds.offsetBy(dx: window.bounds.width, dy: 0)
    host.view.isUserInteractionEnabled = false
    host.view.accessibilityElementsHidden = true
    window.addSubview(host.view)
    host.view.layoutIfNeeded()
    host.view.removeFromSuperview()
  }
}
