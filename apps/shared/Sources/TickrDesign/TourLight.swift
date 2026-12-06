import CoreGraphics
import TickrKit

// What the tour's light shows from one tip to the next, from its parts (TourHost.swift).

extension TourLayer {
  /// `lit` from its parts: where the target will rest while a scroll moves it there (`landing`),
  /// else its own place once settled; while settling, the landing or the last tip's lit area where
  /// this layer drew a tip (also when it is the same step, shown again) and that area is on the
  /// new tip's screen (not `elsewhere`), else nothing.
  static func lit(spot: CGRect?, landing: CGRect? = nil, held: CGRect?, settling: Bool, drawn: TourStep?,
    elsewhere: Bool = false) -> CGRect? {
    guard settling else { return landing ?? spot }
    guard drawn != nil, !elsewhere else { return nil }
    return landing ?? held
  }

  /// `shut` from its parts.
  static func shut(spot: CGRect?, held: CGRect?, settling: Bool, newScreenShown: Bool) -> CGRect? {
    if settling, !newScreenShown { return held }
    return spot ?? held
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
