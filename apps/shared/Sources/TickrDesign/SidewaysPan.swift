#if os(iOS)
import SwiftUI
import UIKit

/// A sideways drag that the scroll view and the popover around it wait for: an iPad popover's own
/// dismissing pan would else take it, and a calendar's month would never turn. A drag that starts
/// up or down is none, and fails at once, so the scroll view takes it: a SwiftUI drag put first
/// takes every direction, and the calendar could not be scrolled by its days.
struct SidewaysPan: UIGestureRecognizerRepresentable {
  /// Told how far the finger has gone sideways, in points, while it moves.
  var moved: @MainActor (CGFloat) -> Void = { _ in }
  /// Told the same as it lifts.
  var ended: @MainActor (CGFloat) -> Void = { _ in }
  /// The system took the touch.
  var cancelled: @MainActor () -> Void = {}

  func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

  func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
    let pan = UIPanGestureRecognizer()
    pan.delegate = context.coordinator
    // Two fingers are a pinch.
    pan.maximumNumberOfTouches = 1
    return pan
  }

  func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
    let distance = pan.translation(in: pan.view).x
    switch pan.state {
    case .began, .changed: moved(distance)
    case .ended: ended(distance)
    case .cancelled, .failed: cancelled()
    default: break
    }
  }

  final class Coordinator: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
      guard let pan = gesture as? UIPanGestureRecognizer else { return false }
      let speed = pan.velocity(in: pan.view)
      return abs(speed.x) > abs(speed.y)
    }

    func gestureRecognizer(
      _ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer
    ) -> Bool {
      other is UIPanGestureRecognizer
    }
  }
}
#endif
