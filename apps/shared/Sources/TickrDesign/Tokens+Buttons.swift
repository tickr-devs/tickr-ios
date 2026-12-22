import SwiftUI

// Measures and timings of the button library (mockup page "common", board ButtonLib): the action
// card (`ActionCard`), its press-and-hold, and the hold durations of each bot command.

public extension Tokens {
  /// How long each command is held before it acts, in seconds, and how a hold behaves. Read by
  /// `ActionCard` and by the screens that place each command.
  enum Hold {
    /// Resume entries and start the bot: they add risk, so a short hold.
    public static let startSeconds = 1.0
    /// Stop the bot.
    public static let stopSeconds = 1.5
    /// Close one position at market.
    public static let closeSeconds = 1.5
    /// Close every open position at market.
    public static let closeAllSeconds = 2.0
    /// Turn live trading on, before Face ID or Touch ID.
    public static let liveOnSeconds = 2.0
    /// How long a hold released early takes to empty, in seconds.
    public static let rollbackSeconds = 0.2
    /// How long a card shows its done state (a checkmark and the result title) once the bot
    /// carried out the command, in seconds, before it is ready again.
    public static let doneSeconds = 2.0
    /// How far, in points, a finger or the pointer may move while holding before the hold is
    /// cancelled (a scroll then wins).
    public static let slop: CGFloat = 12
    /// A hold held to its end that sent nothing (board HoldRefuse): how long its amber wash
    /// drains and the card shakes, in seconds; the shake's offsets in points, five, one per fifth of
    /// that time, back to rest; how long its notice shows, in seconds.
    public static let refuseSeconds = 0.45
    public static let refuseShake: [CGFloat] = [-6, 5, -3, 2, 0]
    public static let refuseNoticeSeconds = 4.0
    /// How long a command's notice (the iPhone's capsule, the Mac and iPad toast) stays once
    /// nobody touches it, in seconds: every notice leaves by itself, a failure too.
    public static let noticeSeconds = 4.0
  }

  /// The one face of every text button (`ButtonFace`, mockup board ButtonLib), and the card link.
  enum Buttons {
    #if os(iOS)
    /// Least height of a button, in points: on the iPhone, and where there is room across (iPad,
    /// the unfolded iPhone).
    public static let height: CGFloat = 48
    public static let wideHeight: CGFloat = 44
    /// Corner radius of a button, in points.
    public static let radius: CGFloat = 12
    /// A button's title (16 pt semibold at the default size), the short detail after it ("Hold"),
    /// and the line under it (13 pt).
    public static let title = Font.system(.callout, weight: .semibold)
    public static let detail = Font.system(.footnote, weight: .medium)
    public static let line = Font.footnote
    /// Padding beside the words, and the space between symbol, title and detail, in points.
    public static let side: CGFloat = 18
    public static let gap: CGFloat = 8
    /// A small button in a card's header: least height, in points.
    public static let smallHeight: CGFloat = 36
    #else
    /// Least height of a button on the Mac, in points.
    public static let height: CGFloat = 32
    /// Corner radius of a button, in points.
    public static let radius: CGFloat = 8
    /// A button's title (13 pt semibold), the short detail after it ("Hold", 11 pt), and the line
    /// under it (12 pt).
    public static let title = Font.system(.body, weight: .semibold)
    public static let detail = Font.system(.subheadline, weight: .medium)
    public static let line = Font.callout
    /// Padding beside the words, and the space between symbol, title and detail, in points.
    public static let side: CGFloat = 12
    public static let gap: CGFloat = 6
    /// A small button in a card's header: least height, in points.
    public static let smallHeight: CGFloat = 26
    #endif
    /// Padding beside a small or compact button's words, in points.
    public static let smallSide: CGFloat = 10
    /// Space between a button and the line under it, in points.
    public static let lineGap: CGFloat = 7
    /// The width the line under a button asks for by itself, in points: a row of commands is
    /// divided by the buttons' widths, and the line wraps under its own.
    public static let lineIdeal: CGFloat = 120
    /// A tinted button's fill in its tone: at rest, under the pointer, pressed.
    public static let tint = 0.14
    public static let tintHover = 0.21
    public static let tintPressed = 0.28
    /// How far a tinted button's words move to the primary text while its fill is deeper.
    public static let deepInk = 0.25
    /// The hold's fill over the tint.
    public static let holdFill = 0.20
    /// The grey button's fill in the primary text: at rest, under the pointer, pressed.
    public static let shade = 0.08
    public static let shadeHover = 0.13
    public static let shadePressed = 0.18
    /// The shade a solid button takes under the pointer and pressed.
    public static let solidShade = 0.12
    /// How far a held or pressed button shrinks (none with Reduce Motion).
    public static let pressedScale: CGFloat = 0.98
    /// Opacity of a disabled button, and of the title while a sent command waits.
    public static let disabledOpacity = 0.38
    public static let waitingTitle = 0.75
    /// A link's capsule: height in points, title, and its blue wash at rest and when lit.
    public static let linkHeight: CGFloat = 30
    public static let link = Font.system(.subheadline, weight: .semibold)
    public static let linkWash = 0.14
    public static let linkWashActive = 0.24
  }
}
