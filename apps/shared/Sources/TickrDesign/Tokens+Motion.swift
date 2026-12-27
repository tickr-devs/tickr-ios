import SwiftUI

public extension Tokens {
  /// Motion: every animation uses one of these curves or durations.
  enum Motion {
    /// Small state changes: a value rolling, a toggle, a selection.
    public static let quick = Animation.snappy(duration: quickSeconds)
    /// Seconds of a small state change.
    public static let quickSeconds = 0.5
    /// Views entering or leaving, list changes, section switches.
    public static let standard = Animation.spring(response: 0.5, dampingFraction: 0.85)
    /// Screens assembling on appear (each card rises), and a figure's first count: a fast start
    /// and a soft stop with no bounce, so the first frame already shows movement (mockup
    /// p-tabinstant).
    public static let entrance = Animation.easeOut(duration: entranceSeconds)
    /// Seconds of one item's entrance.
    public static let entranceSeconds = 0.3
    /// The entrance with Reduce Motion: a fade only.
    public static let entranceFade = Animation.easeOut(duration: 0.2)
    /// Figures filling up: rings, bars, counters.
    public static let fill = Animation.spring(response: 1.2, dampingFraction: 0.9)
    /// Lines drawing themselves on appear.
    public static let draw = Animation.easeOut(duration: drawSeconds)
    /// Delay between cards of a screen as it assembles, in seconds.
    public static let stagger = 0.03
    /// How many items of a screen the stagger spreads: those after start with the last of them,
    /// so a long list arrives with the screen (about 0.5 s in all) instead of trailing in.
    public static let staggeredItems = 7
    /// Seconds a whole screen's entrance takes at most, its last item included.
    public static let screenEntranceSeconds = 0.5
    /// Seconds for a line or a chart to draw itself.
    public static let drawSeconds = 1.4
    /// Seconds of one "live" pulse ring.
    public static let pulseSeconds = 2.4
    /// How far a pulse ring grows, as a multiple of the dot.
    public static let pulseScale: CGFloat = 2.2
    /// How much a button shrinks while pressed.
    public static let pressScale: CGFloat = 0.97
    /// Seconds the pointer rests on a view before its hint appears.
    public static let hintDelay = 0.45
    /// On the phone: seconds a finger holds a view before its hint bubble appears, and seconds the
    /// bubble stays after it appears.
    public static let hintPress = 0.45
    public static let hintShownSeconds = 3.0
    /// How far a live state glyph's pulse outline grows (and today's Trades calendar tile's).
    public static let glyphPulseScale: CGFloat = 1.35
    #if os(iOS)
    /// How far a count grows as it bumps once on a rise (`bumps(on:)`): the iPhone design's `bumpA/B`.
    public static let bumpScale: CGFloat = 1.35
    #else
    /// How far a count grows as it bumps once on a rise (`bumps(on:)`): the Mac design's `bumpA/B`.
    public static let bumpScale: CGFloat = 1.25
    #endif
    /// Seconds of a count's whole bump, grow and settle.
    public static let bumpSeconds = 0.6
    /// Each half of a bump (grow, then settle), so the whole takes `bumpSeconds`.
    public static let bump = Animation.easeInOut(duration: bumpSeconds / 2)
    /// Seconds of one breath of a glow (rings, alarms).
    public static let breatheSeconds = 2.4
    /// How much a breathing glow grows.
    public static let breatheScale: CGFloat = 1.08
    /// iOS opening: seconds the launch screen's mark holds while its level flashes once, then the
    /// mark flies into the Home title as the launch background fades.
    public static let launchHoldSeconds = 0.45
    public static let launchFlySeconds = 0.75
    /// A timing curve, not a spring: it ends exactly at its seconds, where the fade that follows
    /// starts (a spring still trails points behind its target then, and fades beside it).
    public static let launchFly = Animation.easeInOut(duration: launchFlySeconds)
    /// Seconds the landed wordmark stays over Home's own before it goes: a few frames for Home's to
    /// be drawn under it. The two cover each other exactly, so the wait shows nothing; going at
    /// once left the header empty for about 100 ms.
    public static let launchHandoverSeconds = 0.1
    /// Seconds with no finger on the screen, after the opening has finished, before Settings is
    /// built out of sight once (`prewarming`): past the opening's last motion and a flicked list's
    /// coast, while the screen waits for a touch.
    public static let prewarmQuietSeconds = 2.0
    /// Seconds the window shows the plain background before the mark starts drawing.
    public static let openingDelaySeconds = 0.1
    /// Seconds the opening waits for its window to come to the front; then it plays anyway, so a
    /// window opened in the background is never left covered.
    public static let openingWaitSeconds = 1.0
    /// macOS opening (BrandOpening): seconds for the centred mark to draw itself, then its flight
    /// into the Overview header.
    public static let openingDrawSeconds = 0.45
    public static let openingFlySeconds = 0.45
    /// A timing curve for the same reason as `launchFly`.
    public static let openingFly = Animation.easeInOut(duration: openingFlySeconds)
    /// The cross-fade that replaces the opening animation under Reduce Motion.
    public static let launchFadeSeconds = 0.35
    /// Seconds for one turn of the radar sweep.
    public static let rotationSeconds = 3.0
    /// The radar's blips (and the session now dot's ring): how far a ring grows, a multiple of the dot; the second blip's lag, s.
    public static let blipScale: CGFloat = 1.9
    public static let blipLagSeconds = 0.8
    /// macOS opening: when the mark's level slides in, in seconds from the start (after the letter
    /// has nearly drawn), and how long it takes.
    public static let openingSparkDelaySeconds = 0.45
    public static let openingSparkSeconds = 0.25
    /// The opening's level slide: a timing curve that ends at its seconds, like the letter's fade.
    public static let openingSpark = Animation.easeOut(duration: openingSparkSeconds)
    /// Delay between the tiles of a grid (the Trades calendar) as it fills in, in seconds.
    public static let cellStagger = 0.025
    /// How far a calendar tile rises under the pointer, in points.
    public static let cellLift: CGFloat = 2
    /// Seconds a new row's tint takes to fade out (`arrivalFlash`).
    public static let flashSeconds = 1.6
    /// The fade of a new row's tint.
    public static let flash = Animation.easeOut(duration: flashSeconds)
    /// Points per second of the event ticker on every platform, whatever the row's length: slow
    /// enough to read a line as it passes.
    public static let tickerSpeed = 22.0
    /// Seconds between redraws of a clock, an age ("3 s ago") and the session now line, which `nowGlide` moves evenly over one tick.
    public static let clockTickSeconds: TimeInterval = 1
    public static let nowGlide = Animation.linear(duration: clockTickSeconds)
    /// A dot or step popping in (`popIn`): a quick spring that overshoots a little, as the boards'
    /// `pop` (0.5 s, overshooting curve).
    public static let pop = Animation.spring(response: 0.5, dampingFraction: 0.55)
    /// Seconds between the protection chain's steps popping in, top to bottom.
    public static let popStagger = 0.4
  }
}
