import Foundation

/// The first and the last day being chosen in the calendar.
public struct BacktestPeriod: Equatable, Sendable {
  /// Quick choices, in trading days.
  public static let quick = [1, 5, 10, 20]

  /// The days there is history for, oldest first; never empty.
  public let days: [WireDate]
  public private(set) var first: WireDate
  public private(set) var last: WireDate
  /// The first day was pressed and the last is still to come.
  public private(set) var half = false

  /// Nil without a past day.
  public init?(days: [WireDate], first: WireDate?, last: WireDate?) {
    guard let newest = days.last else { return nil }
    self.days = days
    self.last = last ?? newest
    self.first = first ?? last ?? newest
  }

  /// The first press starts a new period, the second ends it, in either order.
  public mutating func press(_ day: WireDate) {
    guard days.contains(day) else { return }
    if half {
      (first, last) = (min(first, day), max(first, day))
    } else {
      (first, last) = (day, day)
    }
    half.toggle()
  }

  /// The newest `count` days.
  public mutating func takeLast(_ count: Int) {
    let found = days.suffix(count)
    guard let first = found.first, let last = found.last else { return }
    (self.first, self.last, half) = (first, last, false)
  }

  public func holds(_ day: WireDate) -> Bool { first <= day && day <= last }

  /// The quick choice the period is, if it is one.
  public var quickChoice: Int? {
    Self.quick.first { count in
      let found = days.suffix(count)
      return found.count == count && found.first == first && found.last == last
    }
  }

  /// The months there are days of, oldest first.
  public var months: [DayCalendar.Month] { Set(days.map { DayCalendar.Month($0) }).sorted() }

  /// The month's weekdays in weeks of five; nil outside the month.
  public static func weeks(of month: DayCalendar.Month) -> [[WireDate?]] {
    DayCalendar.weeks(of: month, days: []).map { $0.map { $0?.day } }
  }
}
