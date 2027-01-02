import Foundation
import TickrKit

/// The Backtest's figures as text: a rule's value in its unit, and what a rule measured at a minute.
public enum BacktestFigures {
  /// Amounts from a million are written in millions.
  static let million: Decimal = 1_000_000
  static let thousand: Decimal = 1_000
  /// Decimals of a volume against the usual one, of MACD, and of RSI and ADX.
  static let timesDigits = 1
  static let macdDigits = 3
  static let countDigits = 0
  /// After an amount in millions, and after a number of times.
  static let millions = "M"
  static let timesSign = "×"
  /// Between what was measured and the level it was held against.
  static let against = " / "
  /// Between two facts on one line, between the ends of a period, between a time and its price.
  static let separator = " · "
  static let dash = " – "
  static let gap = " "
  /// Names of the two bars of stocks that closed the day up and down.
  static let upID = "up"
  static let downID = "down"

  /// "Jan 2".
  static func date(_ day: WireDate) -> String { day.monthDayText() }

  /// "Jan 2 – Jan 16"; one day is written once, with its weekday.
  public static func period(_ first: WireDate, _ last: WireDate) -> String {
    first == last ? DayText.day(first) : date(first) + dash + date(last)
  }

  /// "10%", "$5M", "2×", "5 min", "09:35": a rule's value, `text` as the bot wrote it.
  public static func value(_ text: String, unit: BacktestUnit) -> String {
    guard unit != .time, let number = Decimal(string: text, locale: Locale(identifier: Money.posixLocale))
    else { return text }
    switch unit {
    case .percent: return Percent.set(number)
    case .usd: return amount(number)
    case .times: return "\(number)" + timesSign
    case .minutes: return String(localized: BacktestText.minutes("\(number)"))
    default: return "\(number)"
    }
  }

  /// "$5M", "$2.5M", "$20,000".
  public static func amount(_ value: Decimal) -> String {
    guard value >= million else { return Money.wholeUSD(value) }
    return Money.wholeUSD(value / million) + millions
  }

  /// "36%": the share of trades in plus; a dash without a trade.
  static func won(_ summary: BacktestSummaryV1) -> String {
    summary.wonPercent.map { Percent.plain(points: $0, fractionDigits: countDigits) } ?? Money.missing
  }

  /// What `check` measured: "+12.0%", "$595.9M", "2.3×", "112.00 / 111.58"; a dash before the rule
  /// could be judged.
  public static func measured(_ check: BacktestCheckV1) -> String {
    guard let value = check.value?.value else { return Money.missing }
    switch BacktestRule(rawValue: check.rule) {
    case .risePercent, .maxAboveVwapPercent: return Percent.signed(points: value, fractionDigits: Percent.moverDigits)
    case .tradedUsd: return Money.dollar + Volume.compact(NSDecimalNumber(decimal: value).doubleValue)
    case .volumeTimes: return Money.plain(value, fractionDigits: timesDigits) + timesSign
    case .maxRsi, .minAdx: return Money.number(value, fractionDigits: countDigits)
    case .macdUp: return levels(value, check.limit?.value) { Money.number($0, fractionDigits: macdDigits) }
    case .priceUsd: return Money.price(value)
    default: return levels(value, check.limit?.value, Money.price)
    }
  }

  private static func levels(_ value: Decimal, _ level: Decimal?, _ text: (Decimal) -> String) -> String {
    level.map { text(value) + against + text($0) } ?? text(value)
  }
}
