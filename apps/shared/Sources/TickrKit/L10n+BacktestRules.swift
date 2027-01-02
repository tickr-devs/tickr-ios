import Foundation

/// The words of the Backtest's result and of its rules.
extension BacktestText {
  public static var total: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.total", defaultValue: "Total", bundle: L10n.bundle)
  }
  public static var buysName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.buysName", defaultValue: "Buys", bundle: L10n.bundle)
  }
  /// Share of the trades that ended in plus.
  public static var won: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.won", defaultValue: "Won", bundle: L10n.bundle)
  }
  public static var daysInPlus: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.daysInPlus", defaultValue: "Days in plus", bundle: L10n.bundle)
  }
  public static func daysOf(_ count: String, _ all: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.daysOf", defaultValue: "\(count) of \(all)", bundle: L10n.bundle)
  }
  /// All wins together against all losses together.
  public static var gainPerLoss: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.gainPerLoss", defaultValue: "Won per $1 lost", bundle: L10n.bundle)
  }
  /// The largest fall of the running total from its top.
  public static var deepestFall: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.deepestFall", defaultValue: "Deepest fall", bundle: L10n.bundle)
  }
  public static func withoutBest(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.withoutBest",
      defaultValue: "Without the best \(count) trades",
      bundle: L10n.bundle)
  }
  /// When the total without the best trades is in minus.
  public static var restsOnFew: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.restsOnFew",
      defaultValue: "The plus rests on a few trades. That is rarely repeated.",
      bundle: L10n.bundle)
  }
  public static var compare: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.compare", defaultValue: "Compare rules", bundle: L10n.bundle)
  }
  public static var compareWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.compareWhy",
      defaultValue: "Over the same days and with each set's own money.",
      bundle: L10n.bundle)
  }
  public static var notCalculated: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.notCalculated", defaultValue: "not calculated", bundle: L10n.bundle)
  }
  public static var byDay: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.byDay", defaultValue: "By day", bundle: L10n.bundle)
  }
  public static var howSold: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.howSold", defaultValue: "How it sold", bundle: L10n.bundle)
  }
  public static var closedUp: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.closedUp", defaultValue: "Stocks that closed the day up", bundle: L10n.bundle)
  }
  public static var closedDown: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.closedDown",
      defaultValue: "Stocks that closed the day down",
      bundle: L10n.bundle)
  }
  public static var tradesName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.tradesName", defaultValue: "Trades", bundle: L10n.bundle)
  }
  public static var best: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.best", defaultValue: "Best", bundle: L10n.bundle)
  }
  public static var worst: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.worst", defaultValue: "Worst", bundle: L10n.bundle)
  }
  public static var byTime: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.byTime", defaultValue: "By time", bundle: L10n.bundle)
  }
  public static var noBuys: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.noBuys",
      defaultValue: "These rules bought nothing on these days.",
      bundle: L10n.bundle)
  }
  public static var loosen: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.loosen",
      defaultValue: "Turn off or lower one of the buying rules and look again.",
      bundle: L10n.bundle)
  }
  public static var drawLine: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.drawLine",
      defaultValue: "Tap a set to draw its line on the chart.",
      bundle: L10n.bundle)
  }
  public static var changeMoney: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.changeMoney", defaultValue: "Change the money", bundle: L10n.bundle)
  }
  /// The total as if every order got the price of the chart.
  public static var beforeSlippage: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.beforeSlippage", defaultValue: "Before worse prices", bundle: L10n.bundle)
  }
  public static var lostOnSlippage: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.lostOnSlippage", defaultValue: "Lost on worse prices", bundle: L10n.bundle)
  }
  /// Over the two lines up and down.
  public static var closedName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.closedName", defaultValue: "Stocks that closed the day", bundle: L10n.bundle)
  }
  public static var up: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.up", defaultValue: "Up", bundle: L10n.bundle)
  }
  public static var down: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.down", defaultValue: "Down", bundle: L10n.bundle)
  }
  /// In place of the wins against the losses when nothing was lost.
  public static var noLosses: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.noLosses", defaultValue: "no losses", bundle: L10n.bundle)
  }
  public static func slippageTaken(_ amount: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.slippageTaken",
      defaultValue: "\(amount) of worse prices is already taken off.",
      bundle: L10n.bundle)
  }
  public static var buysWhen: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.buysWhen", defaultValue: "Buys when all of this is true", bundle: L10n.bundle)
  }
  public static var sellsAt: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.sellsAt", defaultValue: "Sells at the first of these", bundle: L10n.bundle)
  }
  public static var money: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.money", defaultValue: "Money", bundle: L10n.bundle)
  }
  /// A rule that is off.
  public static var off: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.off", defaultValue: "off", bundle: L10n.bundle)
  }
  public static var builtInStays: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.builtInStays",
      defaultValue: "A built-in set stays as it is. Change any number and your own copy appears.",
      bundle: L10n.bundle)
  }
  public static var copyMade: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.copyMade", defaultValue: "Your own copy was made.", bundle: L10n.bundle)
  }
  public static var copyAction: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.copyAction", defaultValue: "Make a copy", bundle: L10n.bundle)
  }
  public static var rename: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rename", defaultValue: "Rename", bundle: L10n.bundle)
  }
  public static var delete: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.delete", defaultValue: "Delete", bundle: L10n.bundle)
  }
  public static func deleteAsk(_ title: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.deleteAsk", defaultValue: "Delete \(title)?", bundle: L10n.bundle)
  }
  public static var deleteWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.deleteWhy",
      defaultValue: "The rules go from the server and from every device.",
      bundle: L10n.bundle)
  }
  public static var nameField: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.nameField", defaultValue: "Name of the rules", bundle: L10n.bundle)
  }
  public static var beforeChange: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.beforeChange", defaultValue: "Before the last change", bundle: L10n.bundle)
  }
  public static var notSaved: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.notSaved", defaultValue: "The change was not saved", bundle: L10n.bundle)
  }
  public static var unusable: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.unusable",
      defaultValue: "These rules no longer fit this version. They can only be deleted.",
      bundle: L10n.bundle)
  }
  public static var fromAI: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.fromAI", defaultValue: "Made by AI", bundle: L10n.bundle)
  }
  public static var increase: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.increase", defaultValue: "Increase", bundle: L10n.bundle)
  }
  public static var decrease: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.decrease", defaultValue: "Decrease", bundle: L10n.bundle)
  }
  public static var now: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.now", defaultValue: "Now", bundle: L10n.bundle)
  }
}
