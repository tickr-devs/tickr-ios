import Foundation

extension WireDate {
  /// Between a day's weekday and its date in `dayText`.
  static let daySpace = " "

  /// The day as both apps write it: weekday, then the date, no comma ("Fri Nov 13", "vie 13 nov"),
  /// the New York day whatever the device's time zone (`DayText` in TickrDesign, and a date the bot
  /// names in a reason).
  public static func dayText(_ date: Date, locale: Locale = .autoupdatingCurrent) -> String {
    var weekday = Date.FormatStyle.dateTime.weekday(.abbreviated).locale(locale)
    var month = Date.FormatStyle.dateTime.month(.abbreviated).locale(locale)
    var day = Date.FormatStyle.dateTime.day().locale(locale)
    weekday.timeZone = newYork.timeZone
    month.timeZone = newYork.timeZone
    day.timeZone = newYork.timeZone
    // Spanish puts the day before its month; the system's own US Spanish format does not ("nov 13").
    let dayFirst = locale.language.languageCode == .spanish
    let number = date.formatted(day)
    let name = date.formatted(month)
    return [date.formatted(weekday), dayFirst ? number : name, dayFirst ? name : number].joined(separator: daySpace)
  }

  /// This day as `dayText(_:locale:)` writes it.
  public func dayText(locale: Locale = .autoupdatingCurrent) -> String {
    Self.dayText(noonInNewYork, locale: locale)
  }
}
