import SwiftUI

public extension Tokens {
  /// Sizes of the Backtest's chart and cards, in points at the default text size.
  enum Backtest {
    /// The price scale's width, the height of the times under the plot, and a line of its labels.
    public static let scaleWidth: CGFloat = 62
    public static let timesHeight: CGFloat = 20
    /// The note over the framed stretch: its height with the room under it, its corners.
    public static let noteRoom: CGFloat = 50
    public static let noteRadius: CGFloat = 9
    /// The chart's least height, and its height where the page scrolls.
    public static let plotLeast: CGFloat = 200
    public static let plotHeight: CGFloat = 270
    /// The triangle at a purchase or a sale, its sides and its distance from the price.
    public static let markWidth: CGFloat = 13
    public static let markHeight: CGFloat = 11
    public static let markGap: CGFloat = 3
    /// The price at the chosen trade's triangles: the space around the words.
    public static let plateSide: CGFloat = 7
    public static let plateTop: CGFloat = 3
    #if os(iOS)
    /// An indicator's button, tall enough for a finger.
    public static let signalHeight: CGFloat = 36
    #else
    /// An indicator's button, sized for a pointer.
    public static let signalHeight: CGFloat = 30
    #endif
    /// Corners of an indicator's button.
    public static let signalRadius: CGFloat = 9
    /// Width of the words before a wide screen's row of indicators.
    public static let headingWidth: CGFloat = 136
    /// Least width of a card that has those words beside the indicators; a narrower one puts them above.
    public static let signalsBeside: CGFloat = 560
    /// Least width of one of the trade card's three parts side by side.
    public static let partLeast: CGFloat = 190
    /// Least width of its first part, which holds every rule with what was measured.
    public static let checksLeast: CGFloat = 300
    /// Corners of a set's colour square.
    public static let setRadius: CGFloat = 2.5
    /// Least width of a day in the row of days.
    public static let dayWidth: CGFloat = 104
    /// A stock's line in the day's list.
    public static let sparkWidth: CGFloat = 58
    public static let sparkHeight: CGFloat = 26
    /// The dot on that line at a purchase or a sale.
    public static let sparkDot: CGFloat = 5
    /// Height of the chart of the running total: on a page that scrolls, and on a wide screen.
    public static let moneyHeight: CGFloat = 220
    public static let moneyHeightWide: CGFloat = 300
    /// The thickness of a result's bar, and least width of its words and of its amount.
    public static let barHeight: CGFloat = 8
    public static let barWords: CGFloat = 110
    public static let barAmount: CGFloat = 64
    /// Width of a rule's value between − and +.
    public static let valueWidth: CGFloat = 76
    /// Least width of a column of rules, and of a figure of the result.
    public static let columnLeast: CGFloat = 340
    public static let tileLeast: CGFloat = 130
    /// Width of the calendar where it opens over the screen.
    public static let calendarWidth: CGFloat = 400
    /// Width of the chat with the AI beside the screen, and the least width of a screen that has
    /// room for both; a narrower one opens the chat over itself.
    public static let chatWidth: CGFloat = 356
    public static let chatBeside: CGFloat = 960
    /// Least width of one of the two results of proposed rules.
    public static let proposalHalf: CGFloat = 116
    /// How near a tap must be to a stretch to choose it.
    public static let tapReach: CGFloat = 16

    /// Opacity of every stretch of the chosen indicator, and of the framed one.
    public static let stretch = 0.13
    public static let framed = 0.2
    /// Opacity of the other sets' lines beside the chosen one's.
    public static let otherLine = 0.6
    /// Opacity of the volume bars.
    public static let volume = 0.4
    /// Opacity behind a rule that held or did not.
    public static let verdict = 0.15
  }
}
