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
    /// Change a trading rule: it opens and closes nothing by itself, so the short hold.
    public static let ruleSeconds = 1.0
    /// How long a hold released early takes to empty, in seconds.
    public static let rollbackSeconds = 0.2
    /// How long a card shows its done state (a checkmark and the result title) once the bot
    /// accepted the command, in seconds, before it is ready again.
    public static let doneSeconds = 2.0
    /// How long a card that appeared, moved or became ready takes no press, in seconds: the finger
    /// was there first.
    public static let settleSeconds = 0.5
    /// A short tap lasts less than this, in seconds; a finger that stays this long or longer holds.
    public static let shortTapSeconds = 0.5
    /// How long a card takes no press where it did not stand before the page moved by itself, in
    /// seconds: the time to look at a card, bring the finger to it and land.
    public static let aimSeconds = 1.5
    /// How far apart two moves of the cards can be and still be one scroll gliding on, in seconds.
    public static let glideSeconds = 0.1
    /// How far up or down, in points, a finger that scrolls goes between two moves that count: a
    /// finger that rests shifts by less.
    public static let scrollStep: CGFloat = 2
    /// How long nobody must touch the place of a finished hold before another card standing there
    /// can be pressed, in seconds: longer than the pauses of a finger that repeats the hold.
    public static let repeatSeconds = 4.0
    /// How long that wait can last at most once the other card stands there ready, in seconds,
    /// however often it is pressed: a person in an emergency gets through.
    public static let repeatLimitSeconds = 6.0
    /// How far outside a card, in points, a touch can still reach it: iOS gives a touch between
    /// two controls to the nearer one (at least 6 pt away on an iPhone; the rest is margin).
    public static let touchReach: CGFloat = 20
    /// How near, in points, a press must land to the one before it to be the same finger repeating
    /// it: about a fingertip (the least touch target).
    public static let samePlace: CGFloat = 44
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

  /// Primary, secondary and link buttons (`ActionButtonStyle`).
  enum Buttons {
    #if os(iOS)
    /// Height of a primary or secondary button, in points.
    public static let height: CGFloat = 50
    #else
    /// Height of a primary or secondary button on the Mac, in points.
    public static let height: CGFloat = 32
    #endif
    /// Corner radius of a primary or secondary button, in points.
    public static let radius: CGFloat = 14
    /// A primary or secondary button's title (16 pt semibold at the default size).
    public static let title = Font.system(.callout, weight: .semibold)
    /// A link's capsule: height in points, title, and its blue wash at rest and when lit.
    public static let linkHeight: CGFloat = 30
    public static let link = Font.system(.subheadline, weight: .semibold)
    public static let linkWash = 0.14
    public static let linkWashActive = 0.24
  }

  /// The action card: a tinted card with a tile, the title, the consequence and a TAP or HOLD tag.
  enum ActionCard {
    #if os(iOS)
    /// Least height of a card, in points.
    public static let height: CGFloat = 72
    /// Title (17 pt semibold at the default size; follows Dynamic Type) and consequence (13 pt).
    public static let title = Font.system(.body, weight: .semibold)
    public static let consequence = Font.footnote
    /// Corner radius of the card, in points.
    public static let radius: CGFloat = 20
    /// The tile before the title: side and corner radius, in points, and its symbol's font.
    public static let tile: CGFloat = 44
    public static let tileRadius: CGFloat = 14
    public static let tileSymbol = Font.system(.title3, weight: .semibold)
    /// Space between the tile and the title, in points.
    public static let gap: CGFloat = 14
    /// Padding inside the card, in points: leading, trailing, top and bottom (the bottom leaves
    /// room for the hold bar).
    public static let leading: CGFloat = 12
    public static let trailing: CGFloat = 16
    public static let top: CGFloat = 12
    public static let bottom: CGFloat = 14
    #else
    /// The Mac's sizes, beside its native controls (mockup p-maccards): a card of about 44 pt.
    /// Least height of a card, in points.
    public static let height: CGFloat = 44
    /// Title and consequence: the Mac's body (13 pt) semibold and subheadline (11 pt), the
    /// consequence always under the title.
    public static let title = Font.system(.body, weight: .semibold)
    public static let consequence = Font.subheadline
    /// Corner radius of the card, in points.
    public static let radius: CGFloat = 12
    /// The tile before the title: side and corner radius, in points, and its symbol's font.
    public static let tile: CGFloat = 28
    public static let tileRadius: CGFloat = 8
    public static let tileSymbol = Font.system(.body, weight: .semibold)
    /// Space between the tile and the title, in points.
    public static let gap: CGFloat = 10
    /// Padding inside the card, in points: leading, trailing, top and bottom (the bottom leaves
    /// room for the hold bar).
    public static let leading: CGFloat = 8
    public static let trailing: CGFloat = 12
    public static let top: CGFloat = 7
    public static let bottom: CGFloat = 8
    #endif
    /// Height of the hold bar along the bottom edge, in points.
    public static let bar: CGFloat = 4
    /// The tone's tint at the card's top and bottom, its wash while held, and its border, at
    /// rest and under the pointer.
    public static let tintTop = 0.16
    public static let tintBottom = 0.08
    public static let wash = 0.14
    public static let border = 0.4
    public static let borderHover = 0.7
    /// The tile's tone while a sent command waits for the bot.
    public static let tileLoading = 0.3
    /// How far a held or pressed card shrinks (none with Reduce Motion).
    public static let pressedScale: CGFloat = 0.985
    /// Opacity of a disabled card.
    public static let disabledOpacity = 0.38
  }
}
