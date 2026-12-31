import SwiftUI
import TickrKit

// What the tour's light shows from one tip to the next, from its parts (TourHost.swift).

extension TourLayer {
  /// What the light shows from its parts (`TourLight`): once settled, the target itself; while a
  /// new tip settles, the last tip's target as it moves (`held`, following a scroll), and on a
  /// new screen, or on a layer that drew no tip yet (Settings' own window or sheet), the light
  /// shut (`covered`) and, once the new screen shows, already at the new target, where it opens.
  static func light(
    spot: CGRect?, held: CGRect?, settling: Bool, drawn: TourStep?, screen: TourLight.Screen = .same
  ) -> TourLight {
    guard settling else { return TourLight(area: spot, covered: false) }
    let covered = screen != .same || drawn == nil
    let moved = screen == .left || drawn == nil
    return TourLight(area: covered && moved ? spot : held, covered: covered)
  }

  /// The light closed to a point: the middle of `area`, or of the layer where there is none.
  static func closed(_ area: CGRect?, in size: CGSize) -> CGRect {
    let x = area?.midX ?? size.width / 2
    let y = area?.midY ?? size.height / 2
    return CGRect(x: x, y: y, width: 0, height: 0)
  }

  /// The lit area of `frame` in a layer at `space` (global coordinates), on screen or not.
  static func place(_ frame: CGRect?, in space: CGRect) -> CGRect? {
    frame.map {
      $0.offsetBy(dx: -space.minX, dy: -space.minY).insetBy(dx: -Tokens.Tour.spotPadding, dy: -Tokens.Tour.spotPadding)
    }
  }

  /// The lit area in a layer at `space` (global coordinates): the target's frame grown by the
  /// spot's padding, or nil when less than half of the target is on screen (the tip then stands
  /// in the middle with no arrow). `margins`: the screen around the layer, for one that keeps to the
  /// safe area.
  static func spot(_ frame: CGRect?, in space: CGRect, margins: EdgeInsets = EdgeInsets()) -> CGRect? {
    guard let local = place(frame, in: space) else { return nil }
    let screen = CGRect(x: -margins.leading, y: -margins.top, width: space.width + margins.leading + margins.trailing,
      height: space.height + margins.top + margins.bottom)
    let shown = screen.intersection(local)
    guard !shown.isNull, shown.height >= local.height / 2, shown.width >= local.width / 2 else { return nil }
    return local
  }

  /// `frame` to whole points: the tail of a scroll's spring moves a target by fractions of a point
  /// for a while, which is holding still to the eye.
  static func whole(_ frame: CGRect) -> CGRect {
    CGRect(x: frame.minX.rounded(), y: frame.minY.rounded(), width: frame.width.rounded(), height: frame.height.rounded())
  }

  /// Whether `step`'s best target (its first) is on screen.
  static func bestShown(_ step: TourStep, frames: [TourTarget: CGRect]) -> Bool {
    guard let best = step.targets.first else { return true }
    return frames[best] != nil
  }
}

/// Where the tour's light stands and whether it is shut there (`TourLayer.light`).
struct TourLight: Equatable {
  /// The lit area, in the window's coordinates; nil where there is none.
  let area: CGRect?
  /// The light is shut: the dim covers the area too, and the ring is not drawn.
  let covered: Bool

  /// The screen of a settling tip against the last tip's (`Tour.heldElsewhere`, `screenLeft`).
  enum Screen {
    /// The new tip is on the same screen, shown all along.
    case same
    /// The new tip is on another screen, which has not shown yet.
    case leaving
    /// The screen shown has left the last tip's.
    case left
  }
}
