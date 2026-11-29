import Foundation

/// Texts of the trading day calendar (`TradingDayPicker`): the iPhone's day sheet and the Mac and
/// iPad day popover.
public enum DayPickWords {
  static var bundle: LocalizedStringResource.BundleDescription { L10n.bundle }

  /// The quick chip back to the live day.
  public static var todayLive: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.todayLive", defaultValue: "Today · live", bundle: bundle)
  }
  /// The quick chip to the newest recorded trading day before today.
  public static var lastDay: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.lastDay", defaultValue: "Last trading day", bundle: bundle)
  }
  /// A weekday the market is closed (a holiday): it can't be picked.
  public static var closed: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.closed", defaultValue: "Closed", bundle: bundle)
  }
  /// The next session's cell.
  public static var next: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.next", defaultValue: "Next", bundle: bundle)
  }
  /// A half day's mark in its cell.
  public static var halfMark: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.halfMark", defaultValue: "½", bundle: bundle)
  }
  /// Legend items.
  public static var profit: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.profit", defaultValue: "Profit", bundle: bundle)
  }
  public static var loss: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.loss", defaultValue: "Loss", bundle: bundle)
  }
  public static var needsLook: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.needsLook", defaultValue: "Needs a look", bundle: bundle)
  }
  public static var halfDay: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.halfDay", defaultValue: "Half day", bundle: bundle)
  }
  /// The month's recorded days and their total ("19 days · −$287.29").
  public static func monthTotal(_ days: Int, _ total: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.monthTotal", defaultValue: "\(days) days · \(total)", bundle: bundle)
  }
  /// The picked day's trade count.
  public static func trades(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.trades", defaultValue: "\(count) trades", bundle: bundle)
  }
  /// The picked day's wins and losses ("2 W · 1 L").
  public static func winsLosses(_ wins: Int, _ losses: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.winsLosses", defaultValue: "\(wins) W · \(losses) L", bundle: bundle)
  }
  /// The summary of today, which the calendar does not total while it trades.
  public static var liveSummary: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.liveSummary", defaultValue: "Live: the day is still trading", bundle: bundle)
  }
  /// The primary button under the summary.
  public static var show: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.show", defaultValue: "Show this day", bundle: bundle)
  }
  /// The month arrows, for VoiceOver.
  public static var previousMonth: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.previousMonth", defaultValue: "Previous month", bundle: bundle)
  }
  public static var nextMonth: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.nextMonth", defaultValue: "Next month", bundle: bundle)
  }
  /// What VoiceOver says of a cell's result.
  public static func profitWords(_ amount: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.profitWords", defaultValue: "profit \(amount)", bundle: bundle)
  }
  public static func lossWords(_ amount: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.lossWords", defaultValue: "loss \(amount)", bundle: bundle)
  }
  public static var evenWords: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.evenWords", defaultValue: "no gain or loss", bundle: bundle)
  }
  public static var noRecords: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.noRecords", defaultValue: "no records", bundle: bundle)
  }
  public static var nextSession: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.nextSession", defaultValue: "next session", bundle: bundle)
  }
  public static var todayWords: LocalizedStringResource {
    LocalizedStringResource("kit.dayPick.todayWords", defaultValue: "today, live", bundle: bundle)
  }
}
