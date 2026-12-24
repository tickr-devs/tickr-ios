import SwiftUI

// Tokens of the scroll edge hints that stand in for scroll indicators: on the Mac the content
// fades out at an edge with more beyond it (the iPhone and iPad use the system's soft scroll edge),
// and a small capsule with a down chevron sits at the bottom while more is below (on the iPhone
// and iPad in a strip of its own under the content).

public extension Tokens {
  /// Scroll edge hints (`scrollEdgeHints()`).
  enum Scroll {
    #if os(iOS)
    /// The chevron capsule's width and height, in points.
    public static let capsuleWidth: CGFloat = 44
    public static let capsuleHeight: CGFloat = 28
    /// The chevron's point size.
    public static let chevronSize: CGFloat = 13
    /// Height of the strip under a scroll view that holds the chevron, in points: one touch
    /// target, so the capsule sits in it with room above and below.
    public static let stripHeight: CGFloat = 44
    /// On an iPhone in landscape, the height from the screen's bottom edge that the chevron stands
    /// in the middle of, in points: level with the middle of the tab bar there.
    public static let sideSlotHeight: CGFloat = 54
    #else
    /// Height of the fade at an edge with more content beyond it, in points.
    public static let fade: CGFloat = 56
    /// The chevron capsule's width and height, in points.
    public static let capsuleWidth: CGFloat = 40
    public static let capsuleHeight: CGFloat = 24
    /// The chevron's point size.
    public static let chevronSize: CGFloat = 11
    #endif
    /// The chevron's font.
    public static let chevronFont = Font.system(size: chevronSize, weight: .semibold)
    /// How far content must reach past an edge, in points, before that edge hints at more: below
    /// this a rounding difference would leave a hint on a list that is already at its end.
    public static let edgeTolerance: CGFloat = 2
    /// Share of the visible height one tap on the chevron scrolls by: a page, keeping a little of
    /// the last one in view so the eye finds its place.
    public static let pageShare: CGFloat = 0.8
    /// How long a hint takes to fade in or out when an edge is reached or left, in seconds.
    public static let fadeSeconds = 0.2
  }
}
