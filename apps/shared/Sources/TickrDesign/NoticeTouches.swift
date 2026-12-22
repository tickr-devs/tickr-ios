import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Where a floating notice stands and what a finger is doing to it (`noticeTouches(_:dismiss:)`).
public struct NoticeTouch: Equatable, Sendable {
  /// The notices' frame in the window (global coordinates); empty while none shows.
  public var frame = CGRect.zero
  /// How far down the finger has dragged them, in points.
  public var offset: CGFloat = 0
  /// Whether a finger is on them: a notice's timer waits meanwhile.
  public var touching = false

  /// Points of downward travel that dismiss a notice when the finger lifts.
  static let dismissDistance: CGFloat = 24
  /// Points a touch may move and still count as a tap.
  static let tapSlop: CGFloat = 4

  public init() {}

  /// The finger moved `travel` points from where it came down: the notice follows it down only,
  /// a push up belongs to the list under it.
  mutating func drag(_ travel: CGSize) {
    touching = true
    offset = max(0, travel.height)
  }

  /// The finger lifted: whether that dismisses the notice (a tap, or a swipe down far enough).
  static func dismisses(_ travel: CGSize) -> Bool {
    let tapped = abs(travel.height) < tapSlop && abs(travel.width) < tapSlop
    return tapped || travel.height > dismissDistance
  }
}

extension View {
  /// Put on a screen under a floating notice: a touch that begins on the notice dismisses it with a
  /// tap or a swipe down, and a swipe scrolls what is under it as if the notice were not there. No
  /// control under the notice ever gets that touch. The notice itself takes no touches
  /// (`floatingNotice(_:)`). On the Mac the notice takes the click itself (`clickableNotice(dismiss:)`).
  @ViewBuilder
  public func noticeTouches(_ touch: Binding<NoticeTouch>, dismiss: @escaping @MainActor () -> Void) -> some View {
    #if canImport(UIKit)
    gesture(NoticeTouchGesture(touch: touch, dismiss: dismiss))
    #else
    self
    #endif
  }

  /// The notices `noticeTouches(_:dismiss:)` listens for: they tell their frame and follow the finger.
  public func floatingNotice(_ touch: Binding<NoticeTouch>) -> some View {
    onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { touch.wrappedValue.frame = $0 }
      .offset(y: touch.wrappedValue.offset)
      .allowsHitTesting(false)
  }

  /// The Mac's notices: a click on one dismisses it, and neither a click nor a hold there reaches
  /// a control under it, a hold card's hold included.
  public func clickableNotice(dismiss: @escaping @MainActor () -> Void) -> some View {
    contentShape(Rectangle())
      .onTapGesture { dismiss() }
  }
}

#if canImport(UIKit)
/// A press that begins the moment a finger comes down on the notice, so every control under it
/// loses the touch at once, a hold card's hold included. Only the scroll views under it may
/// recognize their pan beside it: a view on top would take the touch from them.
private struct NoticeTouchGesture: UIGestureRecognizerRepresentable {
  @Binding var touch: NoticeTouch
  let dismiss: @MainActor () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

  func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
    let press = UILongPressGestureRecognizer()
    press.minimumPressDuration = 0
    press.allowableMovement = .greatestFiniteMagnitude
    press.delegate = context.coordinator
    return press
  }

  func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
    context.coordinator.frame = touch.frame
  }

  func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
    let point = recognizer.location(in: nil)
    let start = context.coordinator.start ?? point
    let travel = CGSize(width: point.x - start.x, height: point.y - start.y)
    switch recognizer.state {
    case .began:
      context.coordinator.start = point
      touch.drag(.zero)
    case .changed:
      touch.drag(travel)
    case .ended where NoticeTouch.dismisses(travel):
      dismiss()
      release(context)
    default:
      release(context)
    }
  }

  private func release(_ context: Context) {
    context.coordinator.start = nil
    withAnimation(reduceMotion ? nil : Tokens.Motion.quick) {
      touch.offset = 0
      touch.touching = false
    }
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    /// The notices' frame in the window; empty while none shows.
    var frame = CGRect.zero
    /// Where the finger came down.
    var start: CGPoint?

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
      frame.contains(touch.location(in: nil))
    }

    func gestureRecognizer(
      _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
      Self.scrolls(other)
    }

    /// Every other gesture under the notice waits for this press to fail, which it never does once
    /// a finger is on the notice: a tap or a hold there reaches no button and no hold card.
    func gestureRecognizer(
      _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
      !Self.scrolls(other)
    }

    private static func scrolls(_ other: UIGestureRecognizer) -> Bool {
      (other.view as? UIScrollView)?.panGestureRecognizer === other
    }
  }
}
#endif
