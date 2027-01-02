import Foundation

/// The Backtest chart's words and those of the card that says why a stock was bought and sold.
extension BacktestText {
  /// Chart zoom: around the trade.
  public static var trade: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.trade", defaultValue: "Trade", bundle: L10n.bundle)
  }
  /// Chart zoom: around the minute that came closest to a buy.
  public static var near: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.near", defaultValue: "Near", bundle: L10n.bundle)
  }
  /// Chart zoom: the whole day.
  public static var wholeDay: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.wholeDay", defaultValue: "Day", bundle: L10n.bundle)
  }
  public static var zoomIn: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.zoomIn", defaultValue: "Zoom in", bundle: L10n.bundle)
  }
  public static var zoomOut: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.zoomOut", defaultValue: "Zoom out", bundle: L10n.bundle)
  }
  /// Before the ticks of the indicators.
  public static func boughtAt(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.boughtAt", defaultValue: "Bought \(time)", bundle: L10n.bundle)
  }
  public static func buyOf(_ number: String, _ count: String, _ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.buyOf",
      defaultValue: "Buy \(number) of \(count), \(time)",
      bundle: L10n.bundle)
  }
  /// All rules held at this time, and something else kept the buy away.
  public static func refusedAt(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusedAt", defaultValue: "Not bought, \(time)", bundle: L10n.bundle)
  }
  /// Never bought: the minute that came closest.
  public static func closestAt(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.closestAt", defaultValue: "Closest \(time)", bundle: L10n.bundle)
  }
  /// While the day plays.
  public static func nowAt(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.nowAt", defaultValue: "At \(time)", bundle: L10n.bundle)
  }
  public static func rulesMet(_ held: String, _ all: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rulesMet", defaultValue: "\(held) of \(all) rules met", bundle: L10n.bundle)
  }
  /// The short form for a narrow screen.
  public static func met(_ held: String, _ all: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.met", defaultValue: "\(held) of \(all) met", bundle: L10n.bundle)
  }
  /// Said by VoiceOver after an indicator's name.
  public static var isMet: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.isMet", defaultValue: "met", bundle: L10n.bundle)
  }
  public static var isNotMet: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.isNotMet", defaultValue: "not met", bundle: L10n.bundle)
  }
  /// Before the indicators the rules do not use.
  public static var notInRules: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.notInRules", defaultValue: "Not in these rules", bundle: L10n.bundle)
  }
  /// The button that shades where every rule held at once.
  public static var allRules: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.allRules", defaultValue: "All rules", bundle: L10n.bundle)
  }
  /// Which stretch of the chosen indicator is framed.
  public static func spanOf(_ number: String, _ count: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.spanOf", defaultValue: "\(number) of \(count)", bundle: L10n.bundle)
  }
  /// The chosen indicator never held.
  public static var noSpan: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.noSpan", defaultValue: "not that day", bundle: L10n.bundle)
  }
  public static var previousSignal: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.previousSignal", defaultValue: "Previous signal", bundle: L10n.bundle)
  }
  public static var nextSignal: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.nextSignal", defaultValue: "Next signal", bundle: L10n.bundle)
  }
  /// The candle read out above the chart.
  public static func candle(_ time: String, _ minutes: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.candle", defaultValue: "\(time) · \(minutes) min", bundle: L10n.bundle)
  }
  /// The same for a candle of one minute.
  public static func candleMinute(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.candleMinute", defaultValue: "\(time)", bundle: L10n.bundle)
  }
  public static var vwapShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.vwapShort", defaultValue: "VWAP", bundle: L10n.bundle)
  }
  /// At the triangle of the chosen trade.
  public static func buyAt(_ price: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.buyAt", defaultValue: "Buy \(price)", bundle: L10n.bundle)
  }
  public static func sellAt(_ price: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.sellAt", defaultValue: "Sell \(price)", bundle: L10n.bundle)
  }
  /// Open price, one letter.
  public static var openShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.openShort", defaultValue: "O", bundle: L10n.bundle)
  }
  /// High price, one letter.
  public static var highShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.highShort", defaultValue: "H", bundle: L10n.bundle)
  }
  /// Low price, one letter.
  public static var lowShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.lowShort", defaultValue: "L", bundle: L10n.bundle)
  }
  /// Close price, one letter.
  public static var closeShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.closeShort", defaultValue: "C", bundle: L10n.bundle)
  }
  public static var volumeShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.volumeShort", defaultValue: "Vol", bundle: L10n.bundle)
  }
  /// When a signal held.
  public static func spanTimes(_ since: String, _ until: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.spanTimes", defaultValue: "\(since) – \(until)", bundle: L10n.bundle)
  }
  /// A signal that still holds while the day plays.
  public static func spanNow(_ since: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.spanNow", defaultValue: "\(since) – now", bundle: L10n.bundle)
  }
  /// The prices at the two ends of a signal.
  public static func spanPrices(_ first: String, _ last: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.spanPrices", defaultValue: "\(first) → \(last)", bundle: L10n.bundle)
  }
  public static func chartSpoken(_ symbol: String, _ day: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.chartSpoken",
      defaultValue: "Chart of \(symbol) on \(day)",
      bundle: L10n.bundle)
  }
  /// Title of the card that says why.
  public static func boughtFor(_ time: String, _ price: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.boughtFor", defaultValue: "Bought \(time) at \(price)", bundle: L10n.bundle)
  }
  public static func soldFor(_ time: String, _ price: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.soldFor", defaultValue: "Sold \(time) at \(price)", bundle: L10n.bundle)
  }
  /// While the day plays.
  public static var holding: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.holding", defaultValue: "Still holding", bundle: L10n.bundle)
  }
  public static func stopNow(_ price: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.stopNow", defaultValue: "Stop now at \(price).", bundle: L10n.bundle)
  }
  public static var notYet: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.notYet", defaultValue: "Not bought yet", bundle: L10n.bundle)
  }
  public static var notYetWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.notYetWhy",
      defaultValue: "The day is playing. The buy appears when all rules are met.",
      bundle: L10n.bundle)
  }
  public static var shares: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.shares", defaultValue: "Shares", bundle: L10n.bundle)
  }
  public static var paid: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.paid", defaultValue: "Paid", bundle: L10n.bundle)
  }
  /// How long the position was held.
  public static var held: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.held", defaultValue: "Held", bundle: L10n.bundle)
  }
  public static func minutes(_ count: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.minutes", defaultValue: "\(count) min", bundle: L10n.bundle)
  }
  public static var highestLater: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.highestLater", defaultValue: "Highest later that day", bundle: L10n.bundle)
  }
  public static func closestMinute(_ time: String, _ missing: String, _ all: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.closestMinute",
      defaultValue: "The closest minute was \(time): \(missing) of \(all) rules were not met.",
      bundle: L10n.bundle)
  }
  public static var noTrades: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.noTrades",
      defaultValue: "No trades in the buying hours.",
      bundle: L10n.bundle)
  }
  public static var notCounted: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.notCounted",
      defaultValue: "These rules have no result for this day yet.",
      bundle: L10n.bundle)
  }
  public static var showMinute: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.showMinute", defaultValue: "Show this minute", bundle: L10n.bundle)
  }
  public static var askAboutTrade: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.askAboutTrade", defaultValue: "Ask AI about this trade", bundle: L10n.bundle)
  }
  public static var askAboutStock: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.askAboutStock", defaultValue: "Ask AI about it", bundle: L10n.bundle)
  }
}
