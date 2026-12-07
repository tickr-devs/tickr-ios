import SwiftUI
import TickrDesign
import TickrKit
import UIKit.UIGestureRecognizerSubclass

/// Builds Settings once, out of sight, so that its first showing is as quick as the ones after it.
/// The first time SwiftUI builds a screen it looks up the protocols of each of its view types,
/// scanning every conformance record of the app: for Settings that held the main thread about
/// half a second between the gear's tap (or the tour's Settings tip) and the push. The lookups are
/// kept for the process, so one build ahead of time takes them off the tap. SwiftUI builds a view
/// only in a window, so the copy stands beside the window's visible area for one layout and is
/// then taken out. It tells the tour nothing and starts no reads (`prewarming`).
///
/// The build holds the main thread for about a third of a second, so it waits for a quiet
/// moment: no finger on the screen for `Tokens.Motion.prewarmQuietSeconds`, which also lets a
/// flicked list come to rest before it.
@MainActor
enum SettingsPrewarm {
  /// Waits for the quiet moment, then builds the copy in the app's key window; nothing when there
  /// is none or the wait is cancelled.
  static func run(model: AppModel) async {
    let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
    guard let window = windows.first(where: \.isKeyWindow) else { return }
    let touches = TouchWatch()
    window.addGestureRecognizer(touches)
    defer { window.removeGestureRecognizer(touches) }
    let quiet = Duration.seconds(Tokens.Motion.prewarmQuietSeconds)
    while touches.down || ContinuousClock.now - touches.last < quiet {
      let left = touches.down ? quiet : quiet - (ContinuousClock.now - touches.last)
      do { try await Task.sleep(for: left) } catch { return }
    }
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

/// Notes when a finger last touched the window, and whether one is on it now. It never
/// recognizes, delays or cancels a touch, so every other gesture and control works as before.
private final class TouchWatch: UIGestureRecognizer, UIGestureRecognizerDelegate {
  private(set) var last = ContinuousClock.now
  private(set) var down = false

  init() {
    super.init(target: nil, action: nil)
    cancelsTouchesInView = false
    delaysTouchesBegan = false
    delaysTouchesEnded = false
    delegate = self
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    down = true
    last = .now
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    last = .now
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
    lifted(event)
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
    lifted(event)
  }

  /// The last finger left: the touch ends here, and the recognizer is ready for the next one.
  private func lifted(_ event: UIEvent) {
    last = .now
    guard event.allTouches?.allSatisfy({ $0.phase == .ended || $0.phase == .cancelled }) ?? true else { return }
    down = false
    state = .failed
  }

  func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
    shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
    true
  }
}
