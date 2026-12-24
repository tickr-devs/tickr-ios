import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Where the floating notices stand and what a finger is doing to one (`noticeTouches(_:dismiss:)`).
public struct NoticeTouch: Equatable, Sendable {
  /// Each notice's own frame in the window (global coordinates), by the notice's id; empty while
  /// none shows. The room around and between the notices belongs to the controls under it.
  public internal(set) var frames: [String: CGRect] = [:]
  /// The notice the finger came down on, while it is down: that notice's timer waits.
  public private(set) var held: String?
  /// How far down the finger has dragged it, in points.
  private var travelled: CGFloat = 0

  /// Points of downward travel that dismiss a notice when the finger lifts.
  static let dismissDistance: CGFloat = 24
  /// Points a touch may move and still count as a tap.
  static let tapSlop: CGFloat = 4

  public init() {}

  /// The notice at `point`, in the window: a touch that begins there is the notice's, any other
  /// touch is the screen's.
  func notice(at point: CGPoint) -> String? {
    frames.first { $0.value.contains(point) }?.key
  }

  /// How far down the notice `id` is drawn from its place, in points: only the one held moves.
  func offset(of id: String) -> CGFloat { held == id ? travelled : 0 }

  /// A finger came down at `point`.
  mutating func begin(at point: CGPoint) {
    held = notice(at: point)
    travelled = 0
  }

  /// The finger moved `travel` points from where it came down: the notice follows it down only,
  /// a push up belongs to the list under it.
  mutating func drag(_ travel: CGSize) { travelled = max(0, travel.height) }

  /// The finger is gone.
  mutating func release() {
    held = nil
    travelled = 0
  }

  /// The finger lifted: whether that dismisses the notice (a tap, or a swipe down far enough).
  static func dismisses(_ travel: CGSize) -> Bool {
    let tapped = abs(travel.height) < tapSlop && abs(travel.width) < tapSlop
    return tapped || travel.height > dismissDistance
  }
}

/// What a notice's timer is keyed by: it starts again for another notice, and once a finger that
/// was on the notice lifts.
public struct NoticeTimer: Hashable, Sendable {
  public let notice: String
  public let touching: Bool

  public init(notice: String, touching: Bool) {
    self.notice = notice
    self.touching = touching
  }
}

/// One notice's frame, as `floatingNotice(_:id:)` tells it.
private struct NoticeFrame: Equatable, Sendable {
  let id: String
  let frame: CGRect
}

extension View {
  /// Put on a screen under the floating notices: a touch that begins on one dismisses it with a
  /// tap or a swipe down (`dismiss` gets its id), and a swipe scrolls what is under it as if the
  /// notice were not there. No control under the notice ever gets that touch. The notice itself
  /// takes no touches (`floatingNotice(_:id:)`). Nothing changes on the Mac.
  @ViewBuilder
  public func noticeTouches(
    _ touch: Binding<NoticeTouch>, dismiss: @escaping @MainActor (String) -> Void
  ) -> some View {
    #if canImport(UIKit)
    gesture(NoticeTouchGesture(touch: touch, dismiss: dismiss))
    #else
    self
    #endif
  }

  /// Put on the notice's own shape, inside any room around it: `noticeTouches(_:dismiss:)` listens
  /// for touches there, and the notice follows the finger down. Nil `touch` leaves the view as it is.
  public func floatingNotice(_ touch: Binding<NoticeTouch>?, id: String) -> some View {
    onGeometryChange(for: NoticeFrame.self) { proxy in
      NoticeFrame(id: id, frame: proxy.frame(in: .global))
    } action: { new in
      touch?.wrappedValue.frames[new.id] = new.frame
    }
    .onChange(of: id) { old, _ in touch?.wrappedValue.frames[old] = nil }
    .onDisappear { touch?.wrappedValue.frames[id] = nil }
    .offset(y: touch?.wrappedValue.offset(of: id) ?? 0)
    .allowsHitTesting(touch == nil)
  }
}

#if canImport(UIKit)
/// A press that begins the moment a finger comes down on a notice, so every control under it
/// loses the touch at once, a hold card's hold included. Only the scroll views under it may
/// recognize their pan beside it: a view on top would take the touch from them.
private struct NoticeTouchGesture: UIGestureRecognizerRepresentable {
  @Binding var touch: NoticeTouch
  let dismiss: @MainActor (String) -> Void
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
    context.coordinator.touch = touch
  }

  func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
    let point = recognizer.location(in: nil)
    let start = context.coordinator.start ?? point
    let travel = CGSize(width: point.x - start.x, height: point.y - start.y)
    switch recognizer.state {
    case .began:
      context.coordinator.start = point
      touch.begin(at: point)
    case .changed:
      touch.drag(travel)
    case .ended where NoticeTouch.dismisses(travel):
      if let notice = touch.held { dismiss(notice) }
      release(context)
    default:
      release(context)
    }
  }

  private func release(_ context: Context) {
    context.coordinator.start = nil
    withAnimation(reduceMotion ? nil : Tokens.Motion.quick) { touch.release() }
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    /// Where the notices stand.
    var touch = NoticeTouch()
    /// Where the finger came down.
    var start: CGPoint?

    func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive finger: UITouch) -> Bool {
      touch.notice(at: finger.location(in: nil)) != nil
    }

    func gestureRecognizer(
      _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
      NoticeTouch.scrolls(other)
    }

    /// Every other gesture under the notice waits for this press to fail, which it never does once
    /// a finger is on the notice: a tap or a hold there reaches no button and no hold card.
    func gestureRecognizer(
      _ recognizer: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
      !NoticeTouch.scrolls(other)
    }
  }
}

extension NoticeTouch {
  /// Whether `other` is a scroll view's own pan, the one gesture that runs beside a touch on a notice.
  @MainActor
  static func scrolls(_ other: UIGestureRecognizer) -> Bool {
    (other.view as? UIScrollView)?.panGestureRecognizer === other
  }
}
#endif
