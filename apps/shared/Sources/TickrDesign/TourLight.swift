import CoreGraphics
import TickrKit

// What the tour's light shows from one tip to the next, from its parts (TourHost.swift).

extension TourLayer {
  /// `lit` from its parts: the target's own place, which the ring follows as it moves (a screen
  /// scrolling it into view, rows rising in), so the ring flies from one tip's target to the next
  /// at once and never waits. While a tip settles before its screen shows (the last tip still
  /// fades on its own) or before its best target has (a fallback shows first, a new screen still
  /// builds), a layer that drew the last tip keeps that lit area rather than go to a place it
  /// would leave again; a layer that drew none lights nothing yet.
  static func lit(
    spot: CGRect?, held: CGRect?, settling: Bool, drawn: TourStep?, screenShown: Bool = true, bestShown: Bool = true
  ) -> CGRect? {
    let kept = settling && drawn != nil ? held : nil
    guard settling, !screenShown || !bestShown else { return spot ?? kept }
    return kept
  }

  /// The light closed to a point: the middle of `area`, or of the layer where there is none.
  static func closed(_ area: CGRect?, in size: CGSize) -> CGRect {
    let x = area?.midX ?? size.width / 2
    let y = area?.midY ?? size.height / 2
    return CGRect(x: x, y: y, width: 0, height: 0)
  }

  /// Whether `step`'s best target (its first) is on screen.
  static func bestShown(_ step: TourStep, frames: [TourTarget: CGRect]) -> Bool {
    guard let best = step.targets.first else { return true }
    return frames[best] != nil
  }
}
