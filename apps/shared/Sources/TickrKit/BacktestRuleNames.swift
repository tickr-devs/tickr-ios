import Foundation

/// The rules this app has words for, by the bot's names.
public enum BacktestRule: String, CaseIterable, Sendable {
  case risePercent = "rise_percent"
  case priceUsd = "price_usd"
  case tradedUsd = "traded_usd"
  case newHighMinutes = "new_high_minutes"
  case aboveOpeningRange = "above_opening_range"
  case aboveVwap = "above_vwap"
  case trendUp = "trend_up"
  case volumeTimes = "volume_times"
  case maxAboveVwapPercent = "max_above_vwap_percent"
  case maxRsi = "max_rsi"
  case macdUp = "macd_up"
  case minAdx = "min_adx"
  case aboveBand = "above_band"
  case fromTime = "from_time"
  case toTime = "to_time"
  case buysPerStock = "buys_per_stock"
  case stopPercent = "stop_percent"
  case trailPercent = "trail_percent"
  case targetPercent = "target_percent"
  case belowVwapMinutes = "below_vwap_minutes"
  case trendDown = "trend_down"
  case afterMinutes = "after_minutes"
  case flatTime = "flat_time"
  case cashUsd = "cash_usd"
  case positionUsd = "position_usd"
  case positions = "positions"
  case dayLossUsd = "day_loss_usd"
  case slippagePercent = "slippage_percent"
  case volumeSharePercent = "volume_share_percent"
}

extension BacktestText {
  /// What the rule is, before its value; nil for one newer than the app.
  public static func title(_ limit: BacktestLimitV1) -> LocalizedStringResource? {
    BacktestRule(rawValue: limit.rule).flatMap { BacktestRuleText.titles[$0] }
  }
  /// What the rule means, under its name; nil where the name says it all.
  public static func note(_ limit: BacktestLimitV1) -> LocalizedStringResource? {
    BacktestRule(rawValue: limit.rule).flatMap { BacktestRuleText.notes[$0] }
  }
  /// The indicator's button.
  public static func short(_ rule: String) -> LocalizedStringResource? {
    BacktestRule(rawValue: rule).flatMap { BacktestRuleText.shorts[$0] }
  }
  /// What a buying rule asked for, in one line with its limit.
  public static func asks(_ rule: String, limit: String) -> LocalizedStringResource? {
    BacktestRule(rawValue: rule).flatMap { BacktestRuleText.asks(limit)[$0] }
  }
}

extension BacktestRuleText {
  static var titles: [BacktestRule: LocalizedStringResource] {
    [
      .risePercent: entryRisePercentTitle,
      .priceUsd: entryPriceUsdTitle,
      .tradedUsd: entryTradedUsdTitle,
      .newHighMinutes: entryNewHighMinutesTitle,
      .aboveOpeningRange: entryAboveOpeningRangeTitle,
      .aboveVwap: entryAboveVwapTitle,
      .trendUp: entryTrendUpTitle,
      .volumeTimes: entryVolumeTimesTitle,
      .maxAboveVwapPercent: entryMaxAboveVwapPercentTitle,
      .maxRsi: entryMaxRsiTitle,
      .macdUp: entryMacdUpTitle,
      .minAdx: entryMinAdxTitle,
      .aboveBand: entryAboveBandTitle,
      .fromTime: entryFromTimeTitle,
      .toTime: entryToTimeTitle,
      .buysPerStock: entryBuysPerStockTitle,
      .stopPercent: exitStopPercentTitle,
      .trailPercent: exitTrailPercentTitle,
      .targetPercent: exitTargetPercentTitle,
      .belowVwapMinutes: exitBelowVwapMinutesTitle,
      .trendDown: exitTrendDownTitle,
      .afterMinutes: exitAfterMinutesTitle,
      .flatTime: exitFlatTimeTitle,
      .cashUsd: moneyCashUsdTitle,
      .positionUsd: moneyPositionUsdTitle,
      .positions: moneyPositionsTitle,
      .dayLossUsd: moneyDayLossUsdTitle,
      .slippagePercent: moneySlippagePercentTitle,
      .volumeSharePercent: moneyVolumeSharePercentTitle,
    ]
  }

  static var notes: [BacktestRule: LocalizedStringResource] {
    [
      .risePercent: entryRisePercentNote,
      .tradedUsd: entryTradedUsdNote,
      .newHighMinutes: entryNewHighMinutesNote,
      .aboveOpeningRange: entryAboveOpeningRangeNote,
      .aboveVwap: entryAboveVwapNote,
      .trendUp: entryTrendUpNote,
      .volumeTimes: entryVolumeTimesNote,
      .maxAboveVwapPercent: entryMaxAboveVwapPercentNote,
      .maxRsi: entryMaxRsiNote,
      .macdUp: entryMacdUpNote,
      .minAdx: entryMinAdxNote,
      .aboveBand: entryAboveBandNote,
      .fromTime: entryFromTimeNote,
      .trailPercent: exitTrailPercentNote,
      .belowVwapMinutes: exitBelowVwapMinutesNote,
      .trendDown: exitTrendDownNote,
      .flatTime: exitFlatTimeNote,
      .dayLossUsd: moneyDayLossUsdNote,
      .slippagePercent: moneySlippagePercentNote,
      .volumeSharePercent: moneyVolumeSharePercentNote,
    ]
  }

  static var shorts: [BacktestRule: LocalizedStringResource] {
    [
      .risePercent: entryRisePercentShort,
      .priceUsd: entryPriceUsdShort,
      .tradedUsd: entryTradedUsdShort,
      .newHighMinutes: entryNewHighMinutesShort,
      .aboveOpeningRange: entryAboveOpeningRangeShort,
      .aboveVwap: entryAboveVwapShort,
      .trendUp: entryTrendUpShort,
      .volumeTimes: entryVolumeTimesShort,
      .maxAboveVwapPercent: entryMaxAboveVwapPercentShort,
      .maxRsi: entryMaxRsiShort,
      .macdUp: entryMacdUpShort,
      .minAdx: entryMinAdxShort,
      .aboveBand: entryAboveBandShort,
    ]
  }

  static func asks(_ limit: String) -> [BacktestRule: LocalizedStringResource] {
    [
      .risePercent: entryRisePercentAsks(limit),
      .priceUsd: entryPriceUsdAsks(limit),
      .tradedUsd: entryTradedUsdAsks(limit),
      .newHighMinutes: entryNewHighMinutesAsks(limit),
      .aboveOpeningRange: entryAboveOpeningRangeAsks,
      .aboveVwap: entryAboveVwapAsks,
      .trendUp: entryTrendUpAsks,
      .volumeTimes: entryVolumeTimesAsks(limit),
      .maxAboveVwapPercent: entryMaxAboveVwapPercentAsks(limit),
      .maxRsi: entryMaxRsiAsks(limit),
      .macdUp: entryMacdUpAsks,
      .minAdx: entryMinAdxAsks(limit),
      .aboveBand: entryAboveBandAsks,
    ]
  }
}
