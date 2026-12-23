import SwiftUI
import TickrKit
#if canImport(UIKit)
import UIKit.UIGestureRecognizerSubclass
#elseif canImport(AppKit)
import AppKit
#endif

// When the finger (or the mouse button) really lands and leaves, for `HoldGuard`. A card's own
// gesture cannot tell: a card that left the screen under the finger never hears it lift.

extension View {
  /// Tells `HoldGuard` of every touch in this view's window, from before the first press here.
  func watchesFingers() -> some View {
    background { FingerWatchAnchor().allowsHitTesting(false).accessibilityHidden(true) }
  }
}

#if canImport(UIKit)
/// Puts the one `FingerWatch` on the window it comes to stand in.
private struct FingerWatchAnchor: UIViewRepresentable {
  func makeUIView(context: Context) -> Anchor { Anchor() }
  func updateUIView(_ view: Anchor, context: Context) {}

  final class Anchor: UIView {
    override func didMoveToWindow() {
      super.didMoveToWindow()
      guard let window, window.gestureRecognizers?.contains(where: { $0 is FingerWatch }) != true else { return }
      window.addGestureRecognizer(FingerWatch())
    }
  }
}

/// Follows the touches of a window. It never recognizes, delays or cancels one, so every other
/// gesture and control works as before.
private final class FingerWatch: UIGestureRecognizer, UIGestureRecognizerDelegate {
  private let holds = Container.shared.holdGuard()

  init() {
    super.init(target: nil, action: nil)
    cancelsTouchesInView = false
    delaysTouchesBegan = false
    delaysTouchesEnded = false
    delegate = self
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    // A second finger beside one that stays down is not a new press.
    guard event.allTouches?.contains(where: { $0.phase == .moved || $0.phase == .stationary }) != true else { return }
    holds.fingerLanded(at: .now, on: touches.first?.location(in: nil))
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
    guard left(event) else { return }
    holds.fingerLifted(at: .now)
    state = .failed
  }

  /// The system took the touch away: the finger may still be down, and its lift will not be told.
  /// The guard waits for the next landing instead.
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
    if left(event) { state = .failed }
  }

  /// Whether no touch is left on the screen.
  private func left(_ event: UIEvent) -> Bool {
    event.allTouches?.allSatisfy { $0.phase == .ended || $0.phase == .cancelled } ?? true
  }

  override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
  override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }

  func gestureRecognizer(_ own: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
    true
  }
}
#elseif canImport(AppKit)
/// Starts the app's one mouse watch once a card stands in a window.
private struct FingerWatchAnchor: NSViewRepresentable {
  func makeNSView(context: Context) -> NSView {
    Container.shared.mouseWatch().start()
    return NSView()
  }
  func updateNSView(_ view: NSView, context: Context) {}
}

/// Follows the mouse button in all of the app's windows; every event goes on unchanged.
@MainActor
final class MouseWatch {
  private var monitor: Any?

  nonisolated init() {}

  func start() {
    guard monitor == nil else { return }
    let holds = Container.shared.holdGuard()
    monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { event in
      if event.type == .leftMouseDown {
        // On the screen: an alert is a window of its own.
        holds.fingerLanded(at: .now, on: NSEvent.mouseLocation)
      } else {
        holds.fingerLifted(at: .now)
      }
      return event
    }
  }
}

extension Container {
  @MainActor
  var mouseWatch: Factory<MouseWatch> {
    self { MouseWatch() }.singleton
  }
}
#endif
