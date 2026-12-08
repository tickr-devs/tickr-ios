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
    /// Widest a tip grows, in points (the board's 270 px) at the default text size; it grows with
    /// the text size (`TourLayer`) and is narrower where the screen is.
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
    /// The tour bar's height, in points (its round buttons fit it less its padding): a pointer's
    /// size on the Mac, where keys do the same.
    public static let barHeight: CGFloat = 58
    /// The bar's width, in points, centred in the window.
    public static let barWidth: CGFloat = 460
    /// The bar's ✕ and ‹, in points.
    public static let button: CGFloat = 36
    /// The bar's › Next and ✓ Done, in points: the bar's height less its padding.
    public static let nextButton: CGFloat = 42
    #else
    /// The tour bar's height, in points: a finger's size on the iPhone and iPad.
    public static let barHeight: CGFloat = 66
    /// The bar's width on the iPad, in points, centred in the screen beside the sidebar; the
    /// iPhone's bar is as wide as the screen less its margins.
    public static let barWidth: CGFloat = 440
    /// The bar's ✕ and ‹, in points.
    public static let button: CGFloat = 44
    /// The bar's › Next and ✓ Done, in points: the bar's height less its padding.
    public static let nextButton: CGFloat = 50
    #endif
    /// The bar's padding around its buttons and its corner radius, in points.
    public static let barPadding: CGFloat = 8
    public static let barRadius: CGFloat = 30
    /// The bar's distance from the screen's sides and from the tab bar (or the bottom edge), and
    /// the least gap between a tip and the bar, in points.
    public static let barMargin: CGFloat = 12
    /// "4 of 12" under the dots: 11 pt semibold.
    public static let countFont = Font.system(size: 11, weight: .semibold)
    /// A button's glyph, as a share of the button (about 46%), semibold.
    public static let glyph = Font.system(size: button * 0.46, weight: .semibold)
    public static let nextGlyph = Font.system(size: nextButton * 0.46, weight: .semibold)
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
    /// The ring that fills around ✕ while held: its width and its gap from the button, in points,
    /// and its track (the line colour) strength.
    public static let holdRing: CGFloat = 3.5
    public static let holdRingGap: CGFloat = 3
    public static let holdTrack = 0.5
    /// The ring's whole width, in points: the button, the gap and the ring on both sides.
    public static let holdRingSize: CGFloat = button + (holdRingGap + holdRing / 2) * 2
    /// Where the ring starts filling: twelve o'clock, going clockwise.
    public static let holdRingStart = Angle.degrees(-90)
    /// How far, in points, a target may sit from where the tour scrolls it (`TourScrollAim`) before
    /// it is moved again, and how many times a tip moves it again after a scroll stops.
    public static let scrollTolerance: CGFloat = 2
    public static let scrollNudges = 2
    /// How a screen scrolls a tour target into view: an ease-out that ends exactly, in seconds, so
    /// the target holds still at once rather than crawl through a spring's tail before the ring
    /// may move to it.
    public static let scrollSeconds = 0.35
    public static let scroll = Animation.easeOut(duration: scrollSeconds)
    /// From one tip to the next the ring and the tip wait until the new target has held still this
    /// long, in seconds (a pushed screen slides in, a form sizes its rows), and at most
    /// `settleLimit` seconds, then move to it once.
    public static let settle = 0.1
    public static let settleLimit = 1.0
    /// How long a new screen takes to slide or rise in, in seconds (a pushed screen 0.35, a sheet
    /// 0.5): a tip on a new screen waits this long after its target first shows.
    public static let screenSlide = 0.5
    /// From one tip to the next the last tip fades where it stands, in seconds.
    public static let tipLeavesSeconds = 0.15
    public static let tipLeaves = Animation.easeOut(duration: tipLeavesSeconds)
    /// When the screen changes after the last tip started fading, in seconds: once its fade is
    /// drawn to the end.
    public static let screenAfterTip = 0.2
    /// The new tip shows at its own place, grown from this share of its size.
    public static let tipShowScale: CGFloat = 0.96
    /// How long after the ring and the bar start moving the new tip starts showing, in seconds.
    public static let tipShowDelay = 0.15
    /// The "Tour ended" toast: how long it shows, in seconds, and its lift above the iPhone's tab
    /// bar, in points.
    public static let toastSeconds = 3.0
    public static let toastLift: CGFloat = 76
  }
}
