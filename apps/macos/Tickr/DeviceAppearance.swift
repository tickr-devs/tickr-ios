#if os(iOS)
import UIKit

/// The appearance chosen in Settings › Appearance (`Defaults.appearance`), held by every window of
/// the app, its sheets and alerts included; no choice follows the system.
@MainActor
public enum DeviceAppearance {
  /// Puts the stored choice on the app's windows: at each return to the front (a window made
  /// meanwhile takes it then) and when another is chosen.
  public static func apply() {
    let style = style(UserDefaults.standard.string(forKey: Defaults.appearance))
    for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
      for window in scene.windows where window.overrideUserInterfaceStyle != style {
        window.overrideUserInterfaceStyle = style
      }
    }
  }

  /// The windows' style for a stored choice.
  static func style(_ choice: String?) -> UIUserInterfaceStyle {
    switch choice {
    case Defaults.light: .light
    case Defaults.dark: .dark
    default: .unspecified
    }
  }
}
#endif
