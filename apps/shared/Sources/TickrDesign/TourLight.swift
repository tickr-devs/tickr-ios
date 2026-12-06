import CoreGraphics
import TickrKit

// What the tour's light shows from one tip to the next, from its parts (TourHost.swift).

extension TourLayer {
  /// `lit` from its parts: the target's own place once settled; while settling on the same screen,
  /// the last tip's lit area where this layer drew a tip (also when it is the same step, shown
  /// again), else nothing.
  static func lit(spot: CGRect?, held: CGRect?, settling: Bool, drawn: TourStep?, screenChanged: Bool = false)
    -> CGRect? {
    guard settling else { return spot }
    guard drawn != nil, !screenChanged else { return nil }
    return held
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

  /// Whether going from the tip `last` to `next` slides a screen in or out (Settings, pushed or in
  /// a sheet) rather than switching tabs.
  static func slides(from last: TourStep?, to next: TourStep) -> Bool {
    next.screen == .settings || last?.screen == .settings
  }

  /// Whether `step`'s best target (its first) is on screen.
  static func bestShown(_ step: TourStep, frames: [TourTarget: CGRect]) -> Bool {
    guard let best = step.targets.first else { return true }
    return frames[best] != nil
  }
}
