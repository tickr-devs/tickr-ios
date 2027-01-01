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
    /// Turn live trading off: it stops new trades only, so a short hold.
    public static let liveOffSeconds = 1.0
    /// Change a trading rule: it opens and closes nothing by itself, so the short hold.
    public static let ruleSeconds = 1.0
    /// How long a hold released early takes to empty, in seconds.
    public static let rollbackSeconds = 0.2
    /// How long a card shows its done state (a checkmark and the result title) once the bot
    /// carried out the command, in seconds, before it is ready again.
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
    /// however often it is pressed: a person in an emergency gets through. Not for a finger that holds
    /// an answer which takes a short tap (`ActionCard.AfterHold.takesShortTap`): the tap is its way;
    /// nor for Start, which only a pause lets through (`waitsForAPause`).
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
    /// How long the line under a button says why a press did not count, in seconds.
    public static let missedSeconds = 2.0
    /// How long a command's notice (the iPhone's capsule, the Mac and iPad toast) stays once
    /// nobody touches it, in seconds: every notice leaves by itself, a failure too.
    public static let noticeSeconds = 4.0
  }

  /// The one face of every text button (`ButtonFace`, mockup board ButtonLib), and the card link.
  enum Buttons {
    #if os(iOS)
    /// Least height of a button, in points: on the iPhone, and where there is room across (iPad,
    /// the unfolded iPhone).
    public static let height: CGFloat = 50
    public static let wideHeight: CGFloat = 44
    /// Side of the tile with a button's symbol, in points, at each of those heights.
    public static let tile: CGFloat = 34
    public static let wideTile: CGFloat = 28
    /// A button in a list row or a card's header: least height and tile, in points.
    public static let smallHeight: CGFloat = 34
    public static let smallTile: CGFloat = 22
    /// A button's title (16 pt semibold at the default size), its second line (12 pt), and the line
    /// under it (13 pt).
    public static let title = Font.system(.callout, weight: .semibold)
    public static let detail = Font.system(.caption, weight: .medium)
    public static let line = Font.footnote
    /// Padding beside the words, and the space between tile and words, in points.
    public static let side: CGFloat = 18
    public static let gap: CGFloat = 11
    #else
    /// Least height of a button on the Mac, and the side of the tile with its symbol, in points.
    public static let height: CGFloat = 36
    public static let tile: CGFloat = 24
    /// A button in a list row or a card's header: least height and tile, in points.
    public static let smallHeight: CGFloat = 28
    public static let smallTile: CGFloat = 18
    /// A button's title (13 pt semibold), its second line (11 pt), and the line under it (12 pt).
    public static let title = Font.system(.body, weight: .semibold)
    public static let detail = Font.system(.subheadline, weight: .medium)
    public static let line = Font.callout
    /// Padding beside the words, and the space between tile and words, in points.
    public static let side: CGFloat = 14
    public static let gap: CGFloat = 8
    #endif
    /// Corner radius of a button and of its tile, as shares of their height.
    public static let cornerShare: CGFloat = 0.3
    public static let tileCornerShare: CGFloat = 0.29
    /// Corner radius of a quiet button's wash, in points.
    public static let quietRadius: CGFloat = 12
    /// Padding beside a small or compact button's words, and its space between tile and words, in points.
    public static let smallSide: CGFloat = 10
    public static let smallGap: CGFloat = 7
    /// Space between a button's title and its second line, in points.
    public static let titleGap: CGFloat = 1
    /// Space between a button and the line under it, in points.
    public static let lineGap: CGFloat = 7
    /// The width a line in or under a button asks for by itself, in points: a row of commands is
    /// divided by the buttons' titles, and a long line wraps.
    public static let lineIdeal: CGFloat = 120
    /// The least width a line beside a button gets, in points: with less it goes under the button.
    public static let lineBesideLeast: CGFloat = 160
    /// The symbol's font on a tile `side` points wide: half of the tile.
    static func tileGlyph(side: CGFloat) -> Font { .system(size: side * tileGlyphShare, weight: .semibold) }
    /// The tile's symbol, a drawing of the design's own there (its 24-point grid has a margin) and the
    /// spinner as shares of the tile, and how far the tile grows with the
    /// text size.
    public static let tileGlyphShare: CGFloat = 0.5
    public static let tileDrawingShare: CGFloat = 0.6
    public static let tileSpinnerShare: CGFloat = 0.56
    public static let tileGrowth: CGFloat = 1.5
    /// White mixed into the top of the tile's colour, the light on its upper edge, and the opacity
    /// of a switched-off tile.
    public static let tileLight = 0.16
    public static let tileRim = 0.45
    public static let tileOff = 0.65
    /// White over the card in dark mode: the glass itself. Light mode's glass is plain white.
    public static let glassDark = 0.085
    /// The primary text's colour over a button under the pointer, and pressed.
    public static let hoverShade = 0.05
    public static let pressedShade = 0.10
    /// The hold's fill in the tile's colour.
    public static let holdFill = 0.40
    /// The rim's light in dark mode at each of `rimStops` (shares of the diagonal), its line from
    /// top to bottom in light mode, and its strength on a switched-off button.
    public static let rimDark = [0.62, 0.16, 0.07, 0.14, 0.42]
    public static let rimStops: [CGFloat] = [0, 0.22, 0.55, 0.8, 1]
    public static let rimLight = [0.05, 0.16]
    public static let rimOff = 0.35
    /// A button's soft shadow: strength in each mode, blur and drop in points.
    public static let dropDark = 0.55
    public static let dropLight = 0.16
    public static let dropRadius: CGFloat = 7
    public static let dropOffset: CGFloat = 4
    /// How far a pressed and a held button shrink (none with Reduce Motion).
    public static let pressedScale: CGFloat = 0.97
    public static let heldScale: CGFloat = 0.98
    /// Opacity of a switched-off solid or quiet button.
    public static let disabledOpacity = 0.38
    /// A link's capsule: height in points, title, and its blue wash at rest and when lit.
    public static let linkHeight: CGFloat = 30
    public static let link = Font.system(.subheadline, weight: .semibold)
    public static let linkWash = 0.14
    public static let linkWashActive = 0.24
  }
}
