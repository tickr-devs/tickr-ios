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

    #if os(macOS)
    /// The tip's round buttons (✕, ‹, › / ✓), in points: a pointer's size on the Mac, where
    /// keys do the same.
    public static let button: CGFloat = 32
    #else
    /// The tip's round buttons (✕, ‹, › / ✓), in points: a finger's size on the iPhone and iPad.
    public static let button: CGFloat = 44
    #endif
    /// A button's glyph, as a share of the button (about 46%), semibold.
    public static let glyph = Font.system(size: button * 0.46, weight: .semibold)
    /// The fill behind ✕ and ‹: the label colour at this strength.
    public static let buttonFill = 0.09
    /// ‹ on the first tip: drawn dim and disabled, never hidden, so the row keeps its place.
    public static let buttonOff = 0.35
    /// A button while ✕ is held.
    public static let heldScale: CGFloat = 0.92
    /// The progress dots: a dot's size, the gap between dots and the current one's length, in points.
    public static let dot: CGFloat = 5
    public static let dotGap: CGFloat = 4
    public static let dotCurrent: CGFloat = 14
    /// A dot of a tip already shown: the accent at this strength.
    public static let dotDone = 0.45
    /// The dots of tips not yet shown when ✕ was held to the end: their strength and scale.
    public static let dotGone = 0.15
    public static let dotGoneScale: CGFloat = 0.6
    /// How long ✕ (or Esc on the Mac) is held to end the tour, in seconds.
    public static let holdSeconds = 1.2
    /// How far a finger may slide off ✕ while holding it before the hold lets go, in points.
    public static let holdSlop: CGFloat = 44
    /// How fast a hold let go too early resets, in seconds.
    public static let holdResetSeconds = 0.2
    /// The ring that fills around ✕ while held: its width and its gap from the button, in points,
    /// and its track (the line colour) strength.
    public static let holdRing: CGFloat = 3.5
    public static let holdRingGap: CGFloat = 3
    public static let holdTrack = 0.5
    /// The ring's whole width, in points: the button, the gap and the ring on both sides.
    public static let holdRingSize: CGFloat = button + (holdRingGap + holdRing / 2) * 2
    /// Where the ring starts filling: twelve o'clock, going clockwise.
    public static let holdRingStart = Angle.degrees(-90)
    /// The "Tour ended" toast: how long it shows, in seconds, and its lift above the iPhone's tab
    /// bar, in points.
    public static let toastSeconds = 3.0
    public static let toastLift: CGFloat = 76
  }
}
