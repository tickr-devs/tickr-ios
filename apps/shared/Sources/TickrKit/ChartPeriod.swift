import Foundation

/// What one candle spans, the design's period row: minutes inside one day (chosen in a sheet of
/// their own), or a day, week, month or quarter over the years. Each period reads one range in
/// one interval of GET /chart.
public enum ChartPeriod: Hashable, Sendable {
  case minutes(Timeframe)
  case day
  case week
  case month
  case quarter

  /// Candle lengths inside one day, shortest first: the intervals GET /chart serves over a day.
  public static let minuteChoices = ChartRange.oneDay.intervals
  /// The periods after the minutes, shortest first.
  public static let longer: [ChartPeriod] = [.day, .week, .month, .quarter]

  /// The period of a chart read over `range` in `timeframe`; nil for a pair no period reads
  /// (five days of 30-minute candles, a year of weeks).
  public init?(range: ChartRange, timeframe: Timeframe) {
    let period: ChartPeriod = switch timeframe {
    case .d1: .day
    case .w1: .week
    case .mo1: .month
    case .q1: .quarter
    case .m1, .m5, .m30, .h1: .minutes(timeframe)
    }
    guard period.range == range else { return nil }
    self = period
  }

  /// How far back the period's read reaches: one day of minutes, a year of days, five years of
  /// weeks, months or quarters.
  public var range: ChartRange {
    switch self {
    case .minutes: .oneDay
    case .day: .oneYear
    case .week, .month, .quarter: .fiveYears
    }
  }

  /// The candle length the period reads.
  public var timeframe: Timeframe {
    switch self {
    case .minutes(let timeframe): timeframe
    case .day: .d1
    case .week: .w1
    case .month: .mo1
    case .quarter: .q1
    }
  }

  /// The period counts minutes (the row's first chip, which opens their sheet).
  public var isMinutes: Bool {
    if case .minutes = self { true } else { false }
  }
}
