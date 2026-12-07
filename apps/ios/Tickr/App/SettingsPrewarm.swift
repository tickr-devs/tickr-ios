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
/// moment: once `ready` holds, no finger on the screen for `Tokens.Motion.prewarmQuietSeconds`,
/// which also lets a flicked list come to rest before it. The touches are watched from launch,
/// because UIKit shows a touch only to the recognizers already on the window when it began.
@MainActor
enum SettingsPrewarm {
  /// Watches the touches from now, waits for `ready` and the quiet moment, then builds the copy in
  /// the app's window; nothing when there is none or the wait is cancelled.
  static func run(model: AppModel, ready: () -> Bool) async {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    guard let window = scene?.keyWindow ?? scene?.windows.first else { return }
    let touches = TouchWatch()
    window.addGestureRecognizer(touches)
    defer { window.removeGestureRecognizer(touches) }
    let quiet = Duration.seconds(Tokens.Motion.prewarmQuietSeconds)
    var readyAt: ContinuousClock.Instant?
    while true {
      let now = ContinuousClock.now
      if readyAt == nil, ready() { readyAt = now }
      var wait = quiet
      if let readyAt, !touches.down {
        let still = now - max(readyAt, touches.last)
        if still >= quiet { break }
        wait = quiet - still
      }
      do { try await Task.sleep(for: wait) } catch { return }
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

  func gestureRecognizer(_ own: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
    true
  }
}
