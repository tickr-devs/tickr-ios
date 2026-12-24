import Foundation

/// The percent beside the Chart's price with the time it covers, one rule for both apps: today's
/// one-day chart counts from the previous close (`DayChange`), any other from the first shown
/// candle's open, and the words beside it say which.
public struct ChartChange: Hashable, Sendable {
  public enum Period: Hashable, Sendable {
    /// From the previous close.
    case today
    /// From the first candle of a one-day chart, by its time in New York.
    case sinceTime(Date)
    /// From the first candle of a longer chart, by its day in New York.
    case sinceDay(Date)
  }

  /// 0.25 is +25%.
  public let fraction: Decimal
  public let period: Period

  /// `day`: the change from the previous close, nil where the chart does not count from it.
  /// Nil when the first candle has no open to count from.
  public init?(price: Double, first: Candle, day: Decimal?, oneDay: Bool) {
    if let day {
      fraction = day
      period = .today
    } else {
      guard first.open > 0 else { return nil }
      fraction = Decimal((price - first.open) / first.open)
      period = oneDay ? .sinceTime(first.start) : .sinceDay(first.start)
    }
  }

  /// "today", "since 09:30", "since Jun 22", with the year when it is not `now`'s.
  public func words(now: Date = .now, locale: Locale = .autoupdatingCurrent) -> LocalizedStringResource {
    switch period {
    case .today: L10n.chartChangeToday
    case .sinceTime(let start): L10n.chartChangeSinceTime(ClockText.minutes(start))
    case .sinceDay(let start): L10n.chartChangeSince(Self.day(start, now: now, locale: locale))
    }
  }

  /// The words of a change from the previous close, which a loading header is laid out with.
  public static var todayWords: LocalizedStringResource { L10n.chartChangeToday }

  private static func day(_ date: Date, now: Date, locale: Locale) -> String {
    let day = WireDate.monthDayText(date, locale: locale)
    guard !WireDate.newYork.isDate(date, equalTo: now, toGranularity: .year) else { return day }
    var style = Date.FormatStyle.dateTime.year().locale(locale)
    style.timeZone = WireDate.newYork.timeZone
    // Spanish writes no comma before the year ("1 dic 2025").
    let comma = locale.language.languageCode == .spanish ? "" : ","
    return day + comma + WireDate.daySpace + date.formatted(style)
  }
}
