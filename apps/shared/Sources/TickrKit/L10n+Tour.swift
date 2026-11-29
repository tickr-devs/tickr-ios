import Foundation

// The first-run tour's words (mockup page "common", board TourSpec), shared by both apps, in
// English with their Spanish translation in Resources/Localizable.xcstrings.

extension L10n {
  static var tourPaper: LocalizedStringResource {
    LocalizedStringResource("kit.tour.paper", defaultValue: "Paper trading", bundle: bundle)
  }
  static var tourToday: LocalizedStringResource {
    LocalizedStringResource("kit.tour.today", defaultValue: "Your day at a glance", bundle: bundle)
  }
  static var tourTodayLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.todayLine",
      defaultValue: "Net after fees, trades and how many slots are free.", bundle: bundle)
  }
  static var tourFunnel: LocalizedStringResource {
    LocalizedStringResource("kit.tour.funnel", defaultValue: "How many stocks passed each check", bundle: bundle)
  }
  static var tourPosition: LocalizedStringResource {
    LocalizedStringResource("kit.tour.position", defaultValue: "Every position has a stop", bundle: bundle)
  }
  static var tourPositionLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.positionLine",
      defaultValue: "It counts as open only after its stop is confirmed at your broker.", bundle: bundle)
  }
  static var tourControl: LocalizedStringResource {
    LocalizedStringResource("kit.tour.control", defaultValue: "Pause or stop here", bundle: bundle)
  }
  static var tourControlLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.controlLine",
      defaultValue: "One tap pauses new entries or stops the bot. Stops stay at the broker.", bundle: bundle)
  }
  static var tourDays: LocalizedStringResource {
    LocalizedStringResource("kit.tour.days", defaultValue: "Swipe to past days", bundle: bundle)
  }
  static var tourClose: LocalizedStringResource {
    LocalizedStringResource("kit.tour.close", defaultValue: "Close one position or all", bundle: bundle)
  }
  static var tourActivity: LocalizedStringResource {
    LocalizedStringResource("kit.tour.activity", defaultValue: "Every step and its reason", bundle: bundle)
  }
  static var tourActivityLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.activityLine",
      defaultValue: "Activity shows what the bot did and why, including what it skipped.", bundle: bundle)
  }
  static var tourChart: LocalizedStringResource {
    LocalizedStringResource("kit.tour.chart", defaultValue: "Entries, exits and the stop on the price", bundle: bundle)
  }
  static var tourSettings: LocalizedStringResource {
    LocalizedStringResource("kit.tour.settings", defaultValue: "Live, broker key and limits", bundle: bundle)
  }
  static var tourProblems: LocalizedStringResource {
    LocalizedStringResource("kit.tour.problems", defaultValue: "Problems show here first", bundle: bundle)
  }
  static var tourProblemsLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.problemsLine",
      defaultValue: "Connection, broker key or a paused entry.", bundle: bundle)
  }
  static var tourAlerts: LocalizedStringResource {
    LocalizedStringResource("kit.tour.alerts", defaultValue: "Alerts and Live Activity", bundle: bundle)
  }
  static var tourAlertsLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.alertsLine",
      defaultValue: "Stops, fills and problems reach you even with the app closed. Live Activity shows open positions.",
      bundle: bundle)
  }
  static var tourDaysRegular: LocalizedStringResource {
    LocalizedStringResource("kit.tour.daysRegular", defaultValue: "Step back to past days", bundle: bundle)
  }
  static var tourAlertsMac: LocalizedStringResource {
    LocalizedStringResource("kit.tour.alertsMac", defaultValue: "Alerts", bundle: bundle)
  }
  static var tourAlertsMacLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.alertsMacLine",
      defaultValue: "Stops, fills and problems reach you even with the app closed.", bundle: bundle)
  }
}

/// The tour tip's own words, for the tip (TickrDesign) and the ways to play it again.
public enum TourWords {
  /// Where the tip is in the tour: "3 of 12".
  public static func count(_ number: Int, _ total: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.tour.count", defaultValue: "\(number) of \(total)", bundle: L10n.bundle)
  }
  /// Skip tour: ends the tour; it does not start again on its own.
  public static var skip: LocalizedStringResource {
    LocalizedStringResource("kit.tour.skip", defaultValue: "Skip tour", bundle: L10n.bundle)
  }
  /// Next: the tip after this one.
  public static var next: LocalizedStringResource {
    LocalizedStringResource("kit.tour.next", defaultValue: "Next", bundle: L10n.bundle)
  }
  /// Back: the tip before this one.
  public static var back: LocalizedStringResource {
    LocalizedStringResource("kit.tour.back", defaultValue: "Back", bundle: L10n.bundle)
  }
  /// Done, on the last tip: ends the tour.
  public static var done: LocalizedStringResource {
    LocalizedStringResource("kit.tour.done", defaultValue: "Done", bundle: L10n.bundle)
  }
  /// The Settings section (and the Mac's menu) that holds the tour again.
  public static var help: LocalizedStringResource {
    LocalizedStringResource("kit.tour.help", defaultValue: "Help", bundle: L10n.bundle)
  }
  /// The Mac's Help menu item that plays the tour again.
  public static var menu: LocalizedStringResource {
    LocalizedStringResource("kit.tour.menu", defaultValue: "Show the Tour", bundle: L10n.bundle)
  }
  /// The row that plays the tour again from its first tip.
  public static var replay: LocalizedStringResource {
    LocalizedStringResource("kit.tour.replay", defaultValue: "Show the tour again", bundle: L10n.bundle)
  }
}
