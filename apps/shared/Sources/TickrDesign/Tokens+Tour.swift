import SwiftUI

// Measures of the first-run tour's tips (TourHost.swift; mockup page "common", board TourSpec).

public extension Tokens {
  /// The tour's dimmed screen, lit target and tip.
  enum Tour {
    /// How dark the screen around the lit target is: the board's rgba(3,5,12,.62) over the page.
    public static let dim = 0.62
    /// How far the light reaches past the target's edges, in points.
    public static let spotPadding: CGFloat = 6
    /// Corner radius of the lit area, in points: a card's own corner plus the padding.
    public static let spotRadius: CGFloat = Tokens.Radius.card + spotPadding
    /// Width of the accent ring around the lit area, in points (the board's 3 px).
    public static let ring: CGFloat = 3
    /// Widest a tip grows, in points (the board's 270 px); narrower where the screen is.
    public static let tipWidth: CGFloat = 270
    /// Gap between the lit area and the tip's arrow, and the tip's least distance from the
    /// screen's edges, in points.
    public static let gap: CGFloat = 8
    /// Width and height of the tip's arrow, in points.
    public static let arrowWidth: CGFloat = 18
    public static let arrowHeight: CGFloat = 9
    /// The tip's shadow: its blur radius and drop, in points, and its strength.
    public static let shadowRadius: CGFloat = 24
    public static let shadowDrop: CGFloat = 10
    public static let shadowOpacity = 0.35
  }
}
