#if os(macOS)
import AppKit
import QuartzCore
import TickrDesign

/// Switches the app's appearance (Settings, "Appearance · theme") with a short cross-fade, as the
/// design's cards fade their colours. Each visible window's frame layer gets a Core Animation fade
/// transition, so the window server cross-fades from what is on screen to the next frame drawn
/// in the new appearance: nothing is drawn by the app for the old picture, and the switch starts
/// at once. With Reduce Motion it switches without the fade.
@MainActor
enum ThemeFade {
  /// Key of the fade on a window's frame layer.
  static let fadeKey = "theme-fade"

  static func apply(_ appearance: NSAppearance?) {
    if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      for window in NSApplication.shared.windows where window.isVisible {
        // The content view's superview (the window's frame view) holds every layer the window
        // draws, the title bar's too; SwiftUI owns the content view itself.
        guard let layer = window.contentView?.superview?.layer else { continue }
        let fade = CATransition()
        fade.type = .fade
        fade.duration = Tokens.Motion.themeFadeSeconds
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(fade, forKey: fadeKey)
      }
    }
    NSApplication.shared.appearance = appearance
  }
}
#endif
