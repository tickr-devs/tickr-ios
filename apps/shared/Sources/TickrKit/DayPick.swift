import Foundation

/// What the trading day calendar (`TradingDayPicker`) shows of each weekday, from GET /days alone:
/// the day's result, whether the market was closed or open half a day, whether the day needs a
/// look, and which day is the next session. Pure, so the apps and the tests agree.
public enum DayPick {
  /// Least and greatest opacity of a recorded day's tint, scaled by the size of its result
  /// against the month's largest (the p-daypick board's 8–30%).
  public static let leastTint = 0.08
  public static let mostTint = 0.30

  /// What one weekday cell is.
  public enum Kind: Equatable, Sendable {
    /// A recorded trading day: `half` when the market closed early.
    case recorded(DaySummary, half: Bool)
    /// A weekday the market was closed (a holiday): never picked.
    case closed
    /// Today, before the bot recorded it: picked as the live day.
    case today
    /// The bot's next session, ahead of today: never picked.
    case next
    /// A weekday with nothing to show (no records, or ahead of today).
    case empty
    /// A day of a calendar limited to given days (`only`) with no recorded row: picked, with no
    /// result to show.
    case available
  }

  /// The kind of `day`'s cell; `summary` the bot's row of it, `next` the next session's day;
  /// `only` limits the days that can be picked to these, whether recorded or not.
  public static func kind(
    _ day: WireDate, summary: DaySummary?, today: WireDate, next: WireDate?, only: Set<WireDate>? = nil
  ) -> Kind {
    if let only {
      // A calendar of given days (the Lab's replay days): only they can be picked, recorded or not.
      guard only.contains(day) else { return summary?.session == .closed ? .closed : .empty }
      guard let summary else { return .available }
      return .recorded(summary, half: summary.session == .half)
    }
    if let summary {
      switch summary.session {
      case .closed: return .closed
      case .half: return .recorded(summary, half: true)
      default: return .recorded(summary, half: false)
      }
    }
    if day == today { return .today }
    if day == next, day > today { return .next }
    return .empty
  }

  /// The newest recorded day before `today` on which the market was open.
  public static func lastTradingDay(_ days: [DaySummary], before today: WireDate) -> WireDate? {
    days.filter { $0.day < today && $0.session != .closed }.map(\.day).max()
  }

  /// The tint of a day's `result` in a month whose largest result is `largest` (both sizes):
  /// `leastTint` for nothing, `mostTint` for the month's largest.
  public static func tint(_ result: Decimal, largest: Decimal) -> Double {
    guard largest > 0 else { return leastTint }
    let share = NSDecimalNumber(decimal: min(abs(result) / largest, 1)).doubleValue
    return leastTint + (mostTint - leastTint) * share
  }

  /// The largest result, by size, of `month`'s recorded trading days.
  public static func largest(in month: DayCalendar.Month, days: [DaySummary]) -> Decimal {
    days.filter { DayCalendar.Month($0.day) == month && $0.session != .closed }
      .map { abs($0.resultUsd.value) }.max() ?? 0
  }

  /// How many trading days `month` recorded (a closed day not counted).
  public static func recordedDays(in month: DayCalendar.Month, days: [DaySummary]) -> Int {
    days.filter { DayCalendar.Month($0.day) == month && $0.session != .closed }.count
  }
}

extension StatusResponseV1 {
  /// The New York date of the bot's next run by its schedule (`next_start_at`); nil without one.
  public var nextSessionDay: WireDate? {
    schedule.map { WireDate(newYorkDateOf: $0.nextStartAt.date) }
  }
}
