import Foundation

/// The rules' names, one set for the steppers, the indicator buttons and the lines that say why.
/// A rule newer than the app has none and is not shown.
enum BacktestRuleText {
  static var entryRisePercentTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryRisePercent.title",
      defaultValue: "Up on the day at least",
      bundle: L10n.bundle)
  }
  static var entryRisePercentNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryRisePercent.note",
      defaultValue: "against the previous close",
      bundle: L10n.bundle)
  }
  static var entryRisePercentShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryRisePercent.short", defaultValue: "Rise", bundle: L10n.bundle)
  }
  static func entryRisePercentAsks(_ limit: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryRisePercent.asks",
      defaultValue: "Up at least \(limit)",
      bundle: L10n.bundle)
  }
  static var entryPriceUsdTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryPriceUsd.title",
      defaultValue: "Price at least",
      bundle: L10n.bundle)
  }
  static var entryPriceUsdShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryPriceUsd.short", defaultValue: "Price", bundle: L10n.bundle)
  }
  static func entryPriceUsdAsks(_ limit: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryPriceUsd.asks",
      defaultValue: "Price at least \(limit)",
      bundle: L10n.bundle)
  }
  static var entryTradedUsdTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryTradedUsd.title",
      defaultValue: "Traded since 04:00 at least",
      bundle: L10n.bundle)
  }
  static var entryTradedUsdNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryTradedUsd.note",
      defaultValue: "price × shares",
      bundle: L10n.bundle)
  }
  static var entryTradedUsdShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryTradedUsd.short", defaultValue: "Money", bundle: L10n.bundle)
  }
  static func entryTradedUsdAsks(_ limit: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryTradedUsd.asks",
      defaultValue: "Traded at least \(limit)",
      bundle: L10n.bundle)
  }
  static var entryNewHighMinutesTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryNewHighMinutes.title",
      defaultValue: "New high of the last",
      bundle: L10n.bundle)
  }
  static var entryNewHighMinutesNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryNewHighMinutes.note",
      defaultValue: "closes above every one of these minutes",
      bundle: L10n.bundle)
  }
  static var entryNewHighMinutesShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryNewHighMinutes.short",
      defaultValue: "New high",
      bundle: L10n.bundle)
  }
  static func entryNewHighMinutesAsks(_ limit: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryNewHighMinutes.asks",
      defaultValue: "New high of \(limit)",
      bundle: L10n.bundle)
  }
  static var entryAboveOpeningRangeTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveOpeningRange.title",
      defaultValue: "Above the first 15 minutes",
      bundle: L10n.bundle)
  }
  static var entryAboveOpeningRangeNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveOpeningRange.note",
      defaultValue: "closes above the 09:30–09:45 high",
      bundle: L10n.bundle)
  }
  static var entryAboveOpeningRangeShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveOpeningRange.short",
      defaultValue: "15 min",
      bundle: L10n.bundle)
  }
  static var entryAboveOpeningRangeAsks: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveOpeningRange.asks",
      defaultValue: "Above the first 15 min",
      bundle: L10n.bundle)
  }
  static var entryAboveVwapTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveVwap.title", defaultValue: "Above VWAP", bundle: L10n.bundle)
  }
  static var entryAboveVwapNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveVwap.note",
      defaultValue: "the average price paid today",
      bundle: L10n.bundle)
  }
  static var entryAboveVwapShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveVwap.short", defaultValue: "VWAP", bundle: L10n.bundle)
  }
  static var entryAboveVwapAsks: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveVwap.asks", defaultValue: "Above VWAP", bundle: L10n.bundle)
  }
  static var entryTrendUpTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryTrendUp.title", defaultValue: "Rising trend", bundle: L10n.bundle)
  }
  static var entryTrendUpNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryTrendUp.note",
      defaultValue: "average of 9 minutes above average of 20",
      bundle: L10n.bundle)
  }
  static var entryTrendUpShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryTrendUp.short", defaultValue: "Trend", bundle: L10n.bundle)
  }
  static var entryTrendUpAsks: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryTrendUp.asks", defaultValue: "Rising trend", bundle: L10n.bundle)
  }
  static var entryVolumeTimesTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryVolumeTimes.title",
      defaultValue: "Volume of the minute",
      bundle: L10n.bundle)
  }
  static var entryVolumeTimesNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryVolumeTimes.note",
      defaultValue: "times the usual minute",
      bundle: L10n.bundle)
  }
  static var entryVolumeTimesShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryVolumeTimes.short", defaultValue: "Volume", bundle: L10n.bundle)
  }
  static func entryVolumeTimesAsks(_ limit: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryVolumeTimes.asks",
      defaultValue: "Volume at least \(limit)",
      bundle: L10n.bundle)
  }
  static var entryMaxAboveVwapPercentTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMaxAboveVwapPercent.title",
      defaultValue: "Not further above VWAP than",
      bundle: L10n.bundle)
  }
  static var entryMaxAboveVwapPercentNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMaxAboveVwapPercent.note",
      defaultValue: "does not chase",
      bundle: L10n.bundle)
  }
  static var entryMaxAboveVwapPercentShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMaxAboveVwapPercent.short",
      defaultValue: "Near VWAP",
      bundle: L10n.bundle)
  }
  static func entryMaxAboveVwapPercentAsks(_ limit: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMaxAboveVwapPercent.asks",
      defaultValue: "At most \(limit) above VWAP",
      bundle: L10n.bundle)
  }
  static var entryMaxRsiTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMaxRsi.title", defaultValue: "RSI not above", bundle: L10n.bundle)
  }
  static var entryMaxRsiNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMaxRsi.note",
      defaultValue: "does not buy overheated",
      bundle: L10n.bundle)
  }
  static var entryMaxRsiShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMaxRsi.short", defaultValue: "RSI", bundle: L10n.bundle)
  }
  static func entryMaxRsiAsks(_ limit: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMaxRsi.asks",
      defaultValue: "RSI not above \(limit)",
      bundle: L10n.bundle)
  }
  static var entryMacdUpTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMacdUp.title", defaultValue: "MACD rising", bundle: L10n.bundle)
  }
  static var entryMacdUpNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMacdUp.note",
      defaultValue: "MACD above its signal line",
      bundle: L10n.bundle)
  }
  static var entryMacdUpShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMacdUp.short", defaultValue: "MACD", bundle: L10n.bundle)
  }
  static var entryMacdUpAsks: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMacdUp.asks", defaultValue: "MACD rising", bundle: L10n.bundle)
  }
  static var entryMinAdxTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMinAdx.title",
      defaultValue: "Strong rise, ADX at least",
      bundle: L10n.bundle)
  }
  static var entryMinAdxNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMinAdx.note",
      defaultValue: "and buyers stronger than sellers",
      bundle: L10n.bundle)
  }
  static var entryMinAdxShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMinAdx.short", defaultValue: "ADX", bundle: L10n.bundle)
  }
  static func entryMinAdxAsks(_ limit: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryMinAdx.asks",
      defaultValue: "Strong rise, ADX \(limit)+",
      bundle: L10n.bundle)
  }
  static var entryAboveBandTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveBand.title",
      defaultValue: "Above the Bollinger band",
      bundle: L10n.bundle)
  }
  static var entryAboveBandNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveBand.note",
      defaultValue: "closes above the upper band of 20 minutes",
      bundle: L10n.bundle)
  }
  static var entryAboveBandShort: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveBand.short", defaultValue: "Bollinger", bundle: L10n.bundle)
  }
  static var entryAboveBandAsks: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryAboveBand.asks",
      defaultValue: "Above Bollinger band",
      bundle: L10n.bundle)
  }
  static var entryFromTimeTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryFromTime.title", defaultValue: "Buys from", bundle: L10n.bundle)
  }
  static var entryFromTimeNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryFromTime.note", defaultValue: "New York time", bundle: L10n.bundle)
  }
  static var entryToTimeTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryToTime.title", defaultValue: "Last buy at", bundle: L10n.bundle)
  }
  static var entryBuysPerStockTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.entryBuysPerStock.title",
      defaultValue: "Buys of one stock a day",
      bundle: L10n.bundle)
  }
}

// MARK: Selling and the money

extension BacktestRuleText {
  static var exitStopPercentTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitStopPercent.title",
      defaultValue: "Stop below the buy price",
      bundle: L10n.bundle)
  }
  static var exitTrailPercentTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitTrailPercent.title",
      defaultValue: "Stop follows the price up",
      bundle: L10n.bundle)
  }
  static var exitTrailPercentNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitTrailPercent.note",
      defaultValue: "this far below the highest price",
      bundle: L10n.bundle)
  }
  static var exitTargetPercentTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitTargetPercent.title",
      defaultValue: "Takes profit at",
      bundle: L10n.bundle)
  }
  static var exitBelowVwapMinutesTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitBelowVwapMinutes.title",
      defaultValue: "Sells below VWAP after",
      bundle: L10n.bundle)
  }
  static var exitBelowVwapMinutesNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitBelowVwapMinutes.note",
      defaultValue: "minutes in a row",
      bundle: L10n.bundle)
  }
  static var exitTrendDownTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitTrendDown.title",
      defaultValue: "Sells when the trend turns",
      bundle: L10n.bundle)
  }
  static var exitTrendDownNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitTrendDown.note",
      defaultValue: "average of 9 falls below average of 20",
      bundle: L10n.bundle)
  }
  static var exitAfterMinutesTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitAfterMinutes.title",
      defaultValue: "Sells anyway after",
      bundle: L10n.bundle)
  }
  static var exitFlatTimeTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitFlatTime.title",
      defaultValue: "Everything sold by",
      bundle: L10n.bundle)
  }
  static var exitFlatTimeNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.exitFlatTime.note",
      defaultValue: "nothing is held overnight",
      bundle: L10n.bundle)
  }
  static var moneyCashUsdTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.moneyCashUsd.title",
      defaultValue: "Money at the start of each day",
      bundle: L10n.bundle)
  }
  static var moneyPositionUsdTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.moneyPositionUsd.title",
      defaultValue: "Money per position",
      bundle: L10n.bundle)
  }
  static var moneyPositionsTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.moneyPositions.title",
      defaultValue: "Positions at once, at most",
      bundle: L10n.bundle)
  }
  static var moneyDayLossUsdTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.moneyDayLossUsd.title",
      defaultValue: "Stops buying after losing",
      bundle: L10n.bundle)
  }
  static var moneyDayLossUsdNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.moneyDayLossUsd.note", defaultValue: "in one day", bundle: L10n.bundle)
  }
  static var moneySlippagePercentTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.moneySlippagePercent.title",
      defaultValue: "Worse price on every order",
      bundle: L10n.bundle)
  }
  static var moneySlippagePercentNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.moneySlippagePercent.note",
      defaultValue: "buys a bit higher, sells a bit lower",
      bundle: L10n.bundle)
  }
  static var moneyVolumeSharePercentTitle: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.moneyVolumeSharePercent.title",
      defaultValue: "Not more of the market than",
      bundle: L10n.bundle)
  }
  static var moneyVolumeSharePercentNote: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.rule.moneyVolumeSharePercent.note",
      defaultValue: "share of five usual minutes of volume",
      bundle: L10n.bundle)
  }
}
