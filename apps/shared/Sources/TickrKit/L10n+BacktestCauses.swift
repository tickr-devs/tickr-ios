import Foundation

/// Why a trade of the backtest was sold, and why one did not happen.
extension BacktestText {
  /// The rule that sold, in two or three words.
  public static func name(_ exit: BacktestExit) -> LocalizedStringResource {
    switch exit {
    case .stop: BacktestExitText.stopName
    case .trail: BacktestExitText.trailName
    case .target: BacktestExitText.targetName
    case .belowVwap: BacktestExitText.belowVwapName
    case .trendDown: BacktestExitText.trendDownName
    case .afterMinutes: BacktestExitText.afterMinutesName
    case .flatTime: BacktestExitText.flatTimeName
    case .lastTrade: BacktestExitText.lastTradeName
    case .other: BacktestExitText.otherName
    }
  }
  /// The same in a sentence.
  public static func why(_ exit: BacktestExit) -> LocalizedStringResource {
    switch exit {
    case .stop: BacktestExitText.stopWhy
    case .trail: BacktestExitText.trailWhy
    case .target: BacktestExitText.targetWhy
    case .belowVwap: BacktestExitText.belowVwapWhy
    case .trendDown: BacktestExitText.trendDownWhy
    case .afterMinutes: BacktestExitText.afterMinutesWhy
    case .flatTime: BacktestExitText.flatTimeWhy
    case .lastTrade: BacktestExitText.lastTradeWhy
    case .other: BacktestExitText.otherWhy
    }
  }
  /// What kept a buy from happening, in two or three words.
  public static func name(_ refusal: BacktestRefusal) -> LocalizedStringResource {
    switch refusal {
    case .positions: BacktestRefusalText.positionsName
    case .dayLoss: BacktestRefusalText.dayLossName
    case .size: BacktestRefusalText.sizeName
    case .cash: BacktestRefusalText.cashName
    case .thin: BacktestRefusalText.thinName
    case .late: BacktestRefusalText.lateName
    case .other: BacktestRefusalText.otherName
    }
  }
  /// The same in a sentence, with the New York time at which all rules were met.
  public static func why(_ refusal: BacktestRefusal, at time: String) -> LocalizedStringResource {
    switch refusal {
    case .positions: BacktestRefusalText.positionsWhy(time)
    case .dayLoss: BacktestRefusalText.dayLossWhy(time)
    case .size: BacktestRefusalText.sizeWhy(time)
    case .cash: BacktestRefusalText.cashWhy(time)
    case .thin: BacktestRefusalText.thinWhy(time)
    case .late: BacktestRefusalText.lateWhy(time)
    case .other: BacktestRefusalText.otherWhy(time)
    }
  }
}

private enum BacktestExitText {
  static var stopName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.stop", defaultValue: "Stop", bundle: L10n.bundle)
  }
  static var stopWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.stop.why",
      defaultValue: "The price fell to the stop.",
      bundle: L10n.bundle)
  }
  static var trailName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.trail", defaultValue: "Stop that followed", bundle: L10n.bundle)
  }
  static var trailWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.trail.why",
      defaultValue: "The stop followed the price up and sold on the way back.",
      bundle: L10n.bundle)
  }
  static var targetName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.target", defaultValue: "Profit target", bundle: L10n.bundle)
  }
  static var targetWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.target.why",
      defaultValue: "The profit target was reached.",
      bundle: L10n.bundle)
  }
  static var belowVwapName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.belowVwap", defaultValue: "Below VWAP", bundle: L10n.bundle)
  }
  static var belowVwapWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.belowVwap.why",
      defaultValue: "It closed below VWAP for too long.",
      bundle: L10n.bundle)
  }
  static var trendDownName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.trendDown", defaultValue: "Trend turned", bundle: L10n.bundle)
  }
  static var trendDownWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.trendDown.why",
      defaultValue: "The trend turned: the 9-minute average fell below the 20-minute one.",
      bundle: L10n.bundle)
  }
  static var afterMinutesName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.afterMinutes", defaultValue: "Time in trade", bundle: L10n.bundle)
  }
  static var afterMinutesWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.afterMinutes.why",
      defaultValue: "The time for one trade was over.",
      bundle: L10n.bundle)
  }
  static var flatTimeName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.flatTime", defaultValue: "End of day", bundle: L10n.bundle)
  }
  static var flatTimeWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.flatTime.why",
      defaultValue: "Everything is sold at the end of the day.",
      bundle: L10n.bundle)
  }
  static var lastTradeName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.lastTrade", defaultValue: "Last price", bundle: L10n.bundle)
  }
  static var lastTradeWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.lastTrade.why",
      defaultValue: "No more trades in this stock that day. Counted at its last price.",
      bundle: L10n.bundle)
  }
  static var otherName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.other", defaultValue: "Other reason", bundle: L10n.bundle)
  }
  static var otherWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.exit.other.why",
      defaultValue: "Sold by a rule this app does not know yet.",
      bundle: L10n.bundle)
  }
}

private enum BacktestRefusalText {
  static var positionsName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.positions", defaultValue: "No free slot", bundle: L10n.bundle)
  }
  static func positionsWhy(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.positions.why",
      defaultValue: "All rules were met at \(time), but every position was taken.",
      bundle: L10n.bundle)
  }
  static var dayLossName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.dayLoss", defaultValue: "Day loss limit", bundle: L10n.bundle)
  }
  static func dayLossWhy(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.dayLoss.why",
      defaultValue: "All rules were met at \(time), but the day had already lost its limit.",
      bundle: L10n.bundle)
  }
  static var sizeName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.size", defaultValue: "Share too expensive", bundle: L10n.bundle)
  }
  static func sizeWhy(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.size.why",
      defaultValue: "All rules were met at \(time), but one share cost more than the money for one position.",
      bundle: L10n.bundle)
  }
  static var cashName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.cash", defaultValue: "No money left", bundle: L10n.bundle)
  }
  static func cashWhy(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.cash.why",
      defaultValue: "All rules were met at \(time), but the money was in other positions.",
      bundle: L10n.bundle)
  }
  static var thinName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.thin", defaultValue: "Too little volume", bundle: L10n.bundle)
  }
  static func thinWhy(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.thin.why",
      defaultValue: "All rules were met at \(time), but too few shares traded to buy one.",
      bundle: L10n.bundle)
  }
  static var lateName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.late", defaultValue: "No next trade", bundle: L10n.bundle)
  }
  static func lateWhy(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.late.why",
      defaultValue: "All rules were met at \(time), but the stock did not trade soon after.",
      bundle: L10n.bundle)
  }
  static var otherName: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.other", defaultValue: "Other reason", bundle: L10n.bundle)
  }
  static func otherWhy(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.refusal.other.why",
      defaultValue: "All rules were met at \(time), but it was not bought for a reason this app does not know yet.",
      bundle: L10n.bundle)
  }
}
