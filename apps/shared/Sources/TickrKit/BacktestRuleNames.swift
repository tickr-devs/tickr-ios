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
    BacktestRule(rawValue: limit.rule).map(BacktestRuleText.title)
  }
  /// What the rule means, under its name; nil where the name says it all.
  public static func note(_ limit: BacktestLimitV1) -> LocalizedStringResource? {
    BacktestRule(rawValue: limit.rule).flatMap(BacktestRuleText.note)
  }
  /// The indicator's button.
  public static func short(_ rule: String) -> LocalizedStringResource? {
    BacktestRule(rawValue: rule).flatMap(BacktestRuleText.short)
  }
  /// What a buying rule asked for, in one line with its limit.
  public static func asks(_ rule: String, limit: String) -> LocalizedStringResource? {
    BacktestRule(rawValue: rule).flatMap { BacktestRuleText.asks($0, limit) }
  }
}

extension BacktestRuleText {
  static func title(_ rule: BacktestRule) -> LocalizedStringResource {
    switch rule {
    case .risePercent: entryRisePercentTitle
    case .priceUsd: entryPriceUsdTitle
    case .tradedUsd: entryTradedUsdTitle
    case .newHighMinutes: entryNewHighMinutesTitle
    case .aboveOpeningRange: entryAboveOpeningRangeTitle
    case .aboveVwap: entryAboveVwapTitle
    case .trendUp: entryTrendUpTitle
    case .volumeTimes: entryVolumeTimesTitle
    case .maxAboveVwapPercent: entryMaxAboveVwapPercentTitle
    case .maxRsi: entryMaxRsiTitle
    case .macdUp: entryMacdUpTitle
    case .minAdx: entryMinAdxTitle
    case .aboveBand: entryAboveBandTitle
    case .fromTime: entryFromTimeTitle
    case .toTime: entryToTimeTitle
    case .buysPerStock: entryBuysPerStockTitle
    case .stopPercent: exitStopPercentTitle
    case .trailPercent: exitTrailPercentTitle
    case .targetPercent: exitTargetPercentTitle
    case .belowVwapMinutes: exitBelowVwapMinutesTitle
    case .trendDown: exitTrendDownTitle
    case .afterMinutes: exitAfterMinutesTitle
    case .flatTime: exitFlatTimeTitle
    case .cashUsd: moneyCashUsdTitle
    case .positionUsd: moneyPositionUsdTitle
    case .positions: moneyPositionsTitle
    case .dayLossUsd: moneyDayLossUsdTitle
    case .slippagePercent: moneySlippagePercentTitle
    case .volumeSharePercent: moneyVolumeSharePercentTitle
    }
  }

  static func note(_ rule: BacktestRule) -> LocalizedStringResource? {
    switch rule {
    case .risePercent: entryRisePercentNote
    case .tradedUsd: entryTradedUsdNote
    case .newHighMinutes: entryNewHighMinutesNote
    case .aboveOpeningRange: entryAboveOpeningRangeNote
    case .aboveVwap: entryAboveVwapNote
    case .trendUp: entryTrendUpNote
    case .volumeTimes: entryVolumeTimesNote
    case .maxAboveVwapPercent: entryMaxAboveVwapPercentNote
    case .maxRsi: entryMaxRsiNote
    case .macdUp: entryMacdUpNote
    case .minAdx: entryMinAdxNote
    case .aboveBand: entryAboveBandNote
    case .fromTime: entryFromTimeNote
    case .trailPercent: exitTrailPercentNote
    case .belowVwapMinutes: exitBelowVwapMinutesNote
    case .trendDown: exitTrendDownNote
    case .flatTime: exitFlatTimeNote
    case .dayLossUsd: moneyDayLossUsdNote
    case .slippagePercent: moneySlippagePercentNote
    case .volumeSharePercent: moneyVolumeSharePercentNote
    default: nil
    }
  }

  static func short(_ rule: BacktestRule) -> LocalizedStringResource? {
    switch rule {
    case .risePercent: entryRisePercentShort
    case .priceUsd: entryPriceUsdShort
    case .tradedUsd: entryTradedUsdShort
    case .newHighMinutes: entryNewHighMinutesShort
    case .aboveOpeningRange: entryAboveOpeningRangeShort
    case .aboveVwap: entryAboveVwapShort
    case .trendUp: entryTrendUpShort
    case .volumeTimes: entryVolumeTimesShort
    case .maxAboveVwapPercent: entryMaxAboveVwapPercentShort
    case .maxRsi: entryMaxRsiShort
    case .macdUp: entryMacdUpShort
    case .minAdx: entryMinAdxShort
    case .aboveBand: entryAboveBandShort
    default: nil
    }
  }

  static func asks(_ rule: BacktestRule, _ limit: String) -> LocalizedStringResource? {
    switch rule {
    case .risePercent: entryRisePercentAsks(limit)
    case .priceUsd: entryPriceUsdAsks(limit)
    case .tradedUsd: entryTradedUsdAsks(limit)
    case .newHighMinutes: entryNewHighMinutesAsks(limit)
    case .aboveOpeningRange: entryAboveOpeningRangeAsks
    case .aboveVwap: entryAboveVwapAsks
    case .trendUp: entryTrendUpAsks
    case .volumeTimes: entryVolumeTimesAsks(limit)
    case .maxAboveVwapPercent: entryMaxAboveVwapPercentAsks(limit)
    case .maxRsi: entryMaxRsiAsks(limit)
    case .macdUp: entryMacdUpAsks
    case .minAdx: entryMinAdxAsks(limit)
    case .aboveBand: entryAboveBandAsks
    default: nil
    }
  }
}
