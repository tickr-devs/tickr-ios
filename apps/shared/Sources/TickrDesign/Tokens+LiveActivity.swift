import SwiftUI

// Tokens of the iPhone Live Activity (mockup v361, board PLiveStates): the Dynamic Island and the
// Lock Screen card, drawn by the widget extension (apps/ios/Widgets). In their own file because
// Tokens.swift is at SwiftLint's file length limit.

extension Tokens {
  /// The Live Activity's type, marks, rows and buttons.
  public enum LiveActivity {
    /// The compact island's count and day result, in points: the size broker apps use in their
    /// compact island (an 11 pt figure over an 8 pt line), which keeps the island narrow.
    public static let compactSize: CGFloat = 11
    /// The compact island's second line (refresh mark and the update's age), in points.
    public static let compactCaptionSize: CGFloat = 8
    /// The width the compact island's counting age is held to, in points: room for "59:59" at
    /// `compactCaptionSize`. A timer text left free takes all the width it is offered, which
    /// stretches the island and wraps the line.
    public static let compactTimerWidth: CGFloat = 26
    /// The width the compact island's countdown to the bot's next push is held to, in points:
    /// room for "0:15" at `compactCaptionSize`, so the island is no wider than the countdown needs.
    public static let compactCountdownWidth: CGFloat = 20
    /// The room the compact island's trailing side keeps at its edge, in points: a running timer
    /// draws its last digit 1 to 2 pt past the frame it measured, and the island's rounded corner
    /// cuts the second line's last glyph with less than this.
    public static let compactTrailingInset: CGFloat = 5
    /// The width the card's counting age is held to, in points: room for "59:59" at `captionSize`.
    public static let cardTimerWidth: CGFloat = 38
    /// The gap between the compact island's refresh mark and the age, in points.
    public static let compactCaptionGap: CGFloat = 3
    /// The day's result in the card's header, in points.
    public static let headerFigureSize: CGFloat = 20
    /// "Updated 0:12" under the header's result, and the count chip, in points.
    public static let captionSize: CGFloat = 12
    /// A position row's symbol and result, the state line, the pause reason, the silent footnote
    /// and the buttons, in points.
    public static let rowSize: CGFloat = 13

    /// The compact island's count and "!" text.
    public static let compact = Font.system(size: compactSize, weight: .semibold)
    /// The compact island's day result: the system font, narrower than a monospaced one, with
    /// tabular digits (`monospacedDigit` where it is drawn), so a change never shifts it.
    public static let compactFigure = Font.system(size: compactSize, weight: .semibold)
    /// The compact island's second line.
    public static let compactCaption = Font.system(size: compactCaptionSize, weight: .medium)
    /// The day result in the card's header.
    public static let headerFigure = Font.system(size: headerFigureSize, weight: .bold, design: .monospaced)
    /// "Updated 0:12" under the header's result, and the count chip.
    public static let caption = Font.system(size: captionSize, weight: .medium)
    /// The state line, the pause reason and the silent footnote: one text font.
    public static let line = Font.system(size: rowSize, weight: .medium)
    /// A row's symbol.
    public static let symbol = Font.system(size: rowSize, weight: .bold, design: .monospaced)
    /// A row's unrealized result and its "stop $X" in place of a bar.
    public static let figure = Font.system(size: rowSize, weight: .semibold, design: .monospaced)
    /// The buttons' labels.
    public static let button = Font.system(size: rowSize, weight: .medium)

    /// The expanded island's side margins, in points. The island masks its content to a rounded
    /// rectangle concentric with its own outline, so the narrower system margin leaves corners
    /// that cut the ink of text set flush to them (the day's result, a row's symbol and result).
    /// This margin keeps every glyph inside the mask.
    public static let expandedMargin: CGFloat = 26
    /// The expanded island's bottom margin, in points: keeps the buttons above the bottom corners
    /// of the same rounded mask.
    public static let expandedBottomMargin: CGFloat = 20
    /// The buttons' side inset in the expanded island, in points, on top of `expandedMargin`: the
    /// bottom corners curve in more than the sides, and cut the outer buttons' corners without it.
    public static let expandedButtonsInset: CGFloat = 8
    /// The wordmark's mark height in the card's header, in points: its "ickr.bot" is 21 pt.
    public static let wordmark: CGFloat = 24
    /// The wordmark's "t" in the compact island, in points.
    public static let compactMark: CGFloat = 16
    /// The minimal island's ring around the "t", in points: fits the 28 pt circle iOS gives a
    /// minimal presentation set apart from the island.
    public static let minimalRing: CGFloat = 24
    /// The ring's line, in points.
    public static let minimalRingWidth: CGFloat = 2.5
    /// The "t" inside the minimal island's ring, in points.
    public static let minimalMark: CGFloat = 12
    /// The gaps between the compact island's "t", state mark and count, in points.
    public static let compactGap: CGFloat = 5
    /// The gap between the compact island's red "!" and its symbol or "Bot", in points.
    public static let compactBadgeGap: CGFloat = 5
    /// The box every state mark sits in (dot, ring, clock), so the state text always starts at
    /// the same x, in points.
    public static let markBox: CGFloat = 14
    /// Width of a row's symbol column, so the bars of every row line up, in points: holds the
    /// alarm's "!" badge beside a five-letter symbol, so an alarmed row never shifts the bar.
    public static let symbolColumn: CGFloat = 60
    /// Least width of a row's result column, so the bars end together, in points.
    public static let figureColumn: CGFloat = 64
    /// The bar's track and fill height, in points.
    public static let barHeight: CGFloat = 6
    /// The knob at the last price on the bar, in points.
    public static let knob: CGFloat = 12
    /// The buttons' height, in points.
    public static let buttonHeight: CGFloat = 30
    /// The buttons' corner radius, in points.
    public static let buttonRadius: CGFloat = 9
    /// The Lock Screen card's margin on every side, in points, the same in every state.
    public static let cardMargin: CGFloat = 16
    /// The gap between the wordmark line and the state line, in points.
    public static let headerGap: CGFloat = 6
    /// The extra gap above the buttons, in points, on top of the body's own spacing.
    public static let buttonsGap: CGFloat = 4
    /// The count chip's least height and width, in points.
    public static let chipHeight: CGFloat = 16
    /// Most position rows on the card, whose height the system caps at 160 pt: the count of all
    /// is on the Positions button. Fewer are drawn when the words need the room (`ViewThatFits`
    /// in the card's body): a row never pushes a word or a button out of the card.
    public static let maxRows = 1
    /// The rows while entries are paused (the reason takes the row's room) or the bot is silent
    /// (the footnote does).
    public static let quietRows = 0
    /// The rows while the bot is silent or a stale activity waits for a late update: as last
    /// pushed, dimmed to this opacity, because nothing newer has arrived (mockups p-livesilent,
    /// p-silentsplit).
    public static let silentRows: Double = 0.45
  }
}
