import Foundation

/// The words of the Backtest screens, one set for the iPhone, the iPad and the Mac: the screen and
/// its list of a day. The chart's are in `L10n+BacktestChart.swift`, the result's and the rules' in
/// `L10n+BacktestRules.swift`.
public enum BacktestText {
  /// The section's name, the same in both languages.
  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.title", defaultValue: "Backtest", bundle: L10n.bundle)
  }
  /// The part that shows one past day.
  public static var day: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.day", defaultValue: "Day", bundle: L10n.bundle)
  }
  /// The part that shows the money of all chosen days.
  public static var result: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.result", defaultValue: "Result", bundle: L10n.bundle)
  }
  /// The part that changes the rules.
  public static var rulesPart: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rulesPart", defaultValue: "Rules", bundle: L10n.bundle)
  }
  public static var askAI: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.askAI", defaultValue: "Ask AI", bundle: L10n.bundle)
  }
  /// List filter: the stocks the rules bought.
  public static var bought: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.bought", defaultValue: "Bought", bundle: L10n.bundle)
  }
  public static var gainers: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.gainers", defaultValue: "Gainers", bundle: L10n.bundle)
  }
  public static var losers: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.losers", defaultValue: "Losers", bundle: L10n.bundle)
  }
  public static var all: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.all", defaultValue: "All", bundle: L10n.bundle)
  }
  /// Under a stock's result: one buy.
  public static var boughtOnce: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.boughtOnce", defaultValue: "bought", bundle: L10n.bundle)
  }
  /// Under a stock's result.
  public static func buys(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.buys", defaultValue: "\(count) buys", bundle: L10n.bundle)
  }
  public static var notBought: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.notBought", defaultValue: "Not bought", bundle: L10n.bundle)
  }
  /// Under the day's list.
  public static func market(_ up: String, _ down: String, _ held: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.market",
      // swiftlint:disable:next line_length
      defaultValue: "Whole market that day: \(up) up, \(down) down. The history holds \(held) of them: those that rose 10% at some moment and the biggest losers.",
      bundle: L10n.bundle)
  }
  public static var noneBought: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.noneBought",
      defaultValue: "These rules bought nothing on this day.",
      bundle: L10n.bundle)
  }
  public static var seeGainers: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.seeGainers", defaultValue: "See the gainers", bundle: L10n.bundle)
  }
  /// Under a shortened list.
  public static func showAll(_ count: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.showAll", defaultValue: "Show all \(count)", bundle: L10n.bundle)
  }
  /// The money of the chosen rules, in one line.
  public static func moneyLine(_ cash: String, _ each: String, _ most: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.moneyLine",
      defaultValue: "\(cash) · \(each) each · \(most) at once",
      bundle: L10n.bundle)
  }
  /// While the server calculates a run.
  public static func counting(_ done: Int, _ total: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.counting",
      defaultValue: "Calculating \(done) of \(total) days",
      bundle: L10n.bundle)
  }
  public static var startingRun: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.startingRun", defaultValue: "Starting the calculation", bundle: L10n.bundle)
  }
  /// The bot's trading day keeps the server busy; the time is New York's.
  public static func waits(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.waits",
      defaultValue: "New calculations start after the bot's trading day, at \(time). Results from before stay here.",
      bundle: L10n.bundle)
  }
  public static var failed: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.failed", defaultValue: "The backtest did not run", bundle: L10n.bundle)
  }
  public static var catalogFailed: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.catalogFailed",
      defaultValue: "The backtest could not be read",
      bundle: L10n.bundle)
  }
  public static var dayFailed: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.dayFailed", defaultValue: "This day could not be read", bundle: L10n.bundle)
  }
  public static var tradesFailed: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.tradesFailed",
      defaultValue: "The trades could not be read",
      bundle: L10n.bundle)
  }
  public static var chartFailed: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.chartFailed",
      defaultValue: "This chart could not be read",
      bundle: L10n.bundle)
  }
  public static var noHistory: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.noHistory",
      defaultValue: "No past days on the server yet",
      bundle: L10n.bundle)
  }
  public static var noHistoryWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.noHistoryWhy",
      defaultValue: "The backtest needs the prices of past days. They are added on the server.",
      bundle: L10n.bundle)
  }
  public static var retry: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.retry", defaultValue: "Try again", bundle: L10n.bundle)
  }
  /// Under every result.
  public static var simulated: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.simulated",
      defaultValue: "Simulated on past prices. Spread and fees are not counted.",
      bundle: L10n.bundle)
  }
  public static var neverChangesBot: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.neverChangesBot",
      defaultValue: "A backtest never changes the bot. It keeps trading its own rules.",
      bundle: L10n.bundle)
  }
  /// On the demo day, which the app plays by itself.
  public static var notInDemo: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.notInDemo", defaultValue: "No past days in the demo", bundle: L10n.bundle)
  }
  public static var notInDemoWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.notInDemoWhy",
      defaultValue: "Turn the demo day off to use the backtest.",
      bundle: L10n.bundle)
  }
  public static var chooseDays: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.chooseDays", defaultValue: "Choose the days", bundle: L10n.bundle)
  }
  public static var firstDay: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.firstDay", defaultValue: "First day", bundle: L10n.bundle)
  }
  public static var lastDay: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.lastDay", defaultValue: "Last day", bundle: L10n.bundle)
  }
  public static var tapLast: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.tapLast", defaultValue: "Now choose the last day.", bundle: L10n.bundle)
  }
  public static var tapFirst: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.tapFirst",
      defaultValue: "Choose the first and the last day.",
      bundle: L10n.bundle)
  }
  /// Takes the chosen days.
  public static var showDays: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.showDays", defaultValue: "Show these days", bundle: L10n.bundle)
  }
  /// A quick choice of the period.
  public static func lastDays(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.lastDays", defaultValue: "Last \(count) days", bundle: L10n.bundle)
  }

  // MARK: Names given to copies

  /// The name of a copy of `title`: a copy of a copy keeps one ending.
  static func copyTitle(_ title: String) -> String {
    let ending = String(localized: copyEnding)
    return title.hasSuffix(ending) || title.contains(ending + " ") ? title : title + ending
  }
  static var copyAbout: String { String(localized: copyOwn) }
  /// After the name of the set it was copied from.
  private static var copyEnding: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.copyEnding", defaultValue: " · my copy", bundle: L10n.bundle)
  }
  private static var copyOwn: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.copyOwn", defaultValue: "Your copy", bundle: L10n.bundle)
  }
}
