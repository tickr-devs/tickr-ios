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
  /// Tells `HoldGuard` of every touch in this view's window, from before the first press here, and
  /// `place` which window that is.
  func watchesFingers(for place: HoldPlace) -> some View {
    background { FingerWatchAnchor(place: place).allowsHitTesting(false).accessibilityHidden(true) }
  }
}

#if canImport(UIKit)
/// Puts the one `FingerWatch` on the window it comes to stand in.
private struct FingerWatchAnchor: UIViewRepresentable {
  let place: HoldPlace

  func makeUIView(context: Context) -> Anchor {
    let view = Anchor()
    view.place = place
    return view
  }
  func updateUIView(_ view: Anchor, context: Context) {}

  final class Anchor: UIView {
    var place: HoldPlace?

    override func didMoveToWindow() {
      super.didMoveToWindow()
      // Taken off its window the card keeps the last one: that is where it was held.
      guard let window else { return }
      place?.window = ObjectIdentifier(window)
      place?.local = { [weak self] in self?.convert($0, from: nil) }
      guard window.gestureRecognizers?.contains(where: { $0 is FingerWatch }) != true else { return }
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
    var beside = event.allTouches?.contains { $0.phase == .moved || $0.phase == .stationary } == true
    for touch in touches {
      holds.fingerLanded(at: .now, on: touch.location(in: nil), finger: ObjectIdentifier(touch), beside: beside)
      beside = true
    }
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    for touch in touches { holds.fingerMoved(to: touch.location(in: nil), finger: ObjectIdentifier(touch), at: .now) }
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
    guard left(event) else {
      for touch in touches { holds.fingerLeft(ObjectIdentifier(touch), at: .now) }
      return
    }
    holds.fingerLifted(at: .now)
    state = .failed
  }

  /// The system took the touch away: the finger may still be down, and its lift will not be told.
  /// The guard waits for the next landing instead.
  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
    guard left(event) else {
      for touch in touches { holds.fingerLeft(ObjectIdentifier(touch), at: .now) }
      return
    }
    holds.fingerCancelled()
    state = .failed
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
  let place: HoldPlace

  func makeNSView(context: Context) -> Anchor {
    Container.shared.mouseWatch().start()
    let view = Anchor()
    view.place = place
    return view
  }
  func updateNSView(_ view: Anchor, context: Context) {}

  final class Anchor: NSView {
    var place: HoldPlace?

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard let window else { return }
      place?.window = ObjectIdentifier(window)
      place?.local = { [weak self] in self?.fromTop($0) }
    }

    /// Where in the card the point `screen` of the screen is, from the card's top left corner.
    private func fromTop(_ screen: CGPoint) -> CGPoint? {
      guard let window else { return nil }
      let point = convert(window.convertPoint(fromScreen: screen), from: nil)
      return CGPoint(x: point.x, y: isFlipped ? point.y : bounds.height - point.y)
    }
  }
}

/// Follows the mouse button, the wheel and the keys in all of the app's windows; every event goes on unchanged.
@MainActor
final class MouseWatch {
  private var monitor: Any?

  nonisolated init() {}

  func start() {
    guard monitor == nil else { return }
    let holds = Container.shared.holdGuard()
    monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp, .scrollWheel, .keyDown]) { event in
      switch event.type {
      // On the screen: an alert is a window of its own.
      case .leftMouseDown: holds.fingerLanded(at: .now, on: NSEvent.mouseLocation)
      case .scrollWheel: holds.scrolled(at: .now)
      case .keyDown: if !event.isARepeat { holds.keyPressed(at: .now) }
      default: holds.fingerLifted(at: .now)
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
