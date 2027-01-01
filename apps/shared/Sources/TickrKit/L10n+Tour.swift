import Foundation

// The first-run tour's words (mockup page "common", board TourSpec), shared by both apps, in
// English with their Spanish translation in Resources/Localizable.xcstrings.

extension L10n {
  static var tourPaper: LocalizedStringResource {
    LocalizedStringResource("kit.tour.paper", defaultValue: "Where the bot trades", bundle: bundle)
  }
  static var tourPaperLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.paperLine",
      // swiftlint:disable:next line_length
      defaultValue: "This badge says Paper trading or Live trading. **During the tour it reads Demo:** an example day, nothing is sent to your bot, and your own data comes back when the tour ends.",
      bundle: bundle)
  }
  /// The first tip where the demo day stays after the tour.
  static var tourPaperDemoLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.paperDemoLine",
      // swiftlint:disable:next line_length
      defaultValue: "This badge says Paper trading or Live trading. **On the demo day it reads Demo:** an example day, and nothing is sent anywhere.",
      bundle: bundle)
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
    LocalizedStringResource("kit.tour.position", defaultValue: "Check your stop", bundle: bundle)
  }
  static var tourPositionLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.positionLine",
      defaultValue: "After a fill, check whether the broker has confirmed a stop for all your shares.", bundle: bundle)
  }
  static var tourControl: LocalizedStringResource {
    LocalizedStringResource("kit.tour.control", defaultValue: "Open bot controls", bundle: bundle)
  }
  static var tourControlLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.controlLine",
      defaultValue: "Pause new entries or review the options for stopping the bot.", bundle: bundle)
  }
  static var tourDays: LocalizedStringResource {
    LocalizedStringResource("kit.tour.days", defaultValue: "Tap to open a past day", bundle: bundle)
  }
  static var tourClose: LocalizedStringResource {
    LocalizedStringResource("kit.tour.close", defaultValue: "Close one position or all", bundle: bundle)
  }
  static var tourActivity: LocalizedStringResource {
    LocalizedStringResource("kit.tour.activity", defaultValue: "Review the day", bundle: bundle)
  }
  static var tourActivityLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.activityLine",
      defaultValue: "Review key trading events and recorded reasons for skipped entries.", bundle: bundle)
  }
  static var tourChart: LocalizedStringResource {
    LocalizedStringResource("kit.tour.chart", defaultValue: "Entries, exits and the stop on the price", bundle: bundle)
  }
  static var tourSettings: LocalizedStringResource {
    LocalizedStringResource("kit.tour.settings", defaultValue: "Paper or live trading", bundle: bundle)
  }
  static var tourProblems: LocalizedStringResource {
    LocalizedStringResource("kit.tour.problems", defaultValue: "Problems show here first", bundle: bundle)
  }
  static var tourProblemsLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.problemsLine",
      defaultValue: "Connection, broker key or a paused entry.", bundle: bundle)
  }
  static var tourSettingsLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.settingsLine",
      defaultValue: "Live unlocks when every safety check passes.", bundle: bundle)
  }
  static var tourSettingsMacLine: LocalizedStringResource {
    LocalizedStringResource("kit.tour.settingsMacLine",
      defaultValue: "Settings opens by itself on this step. Later: ⌘ , or Tickr.bot › Settings…", bundle: bundle)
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
  /// End tour: the tip's ✕, held to end the tour; it does not start again on its own.
  public static var end: LocalizedStringResource {
    LocalizedStringResource("kit.tour.end", defaultValue: "End tour", bundle: L10n.bundle)
  }
  /// What the ✕ asks for: shown over it while touched or hovered, and its VoiceOver hint.
  public static var holdToEnd: LocalizedStringResource {
    LocalizedStringResource("kit.tour.holdToEnd", defaultValue: "Hold to end the tour", bundle: L10n.bundle)
  }
  /// Under the ✕'s ask: how many tips ending the tour leaves out.
  public static func left(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.tour.left", defaultValue: "\(count) tips left won't be shown", bundle: L10n.bundle)
  }
  /// The progress dots, for VoiceOver: "Step 4 of 12".
  public static func step(_ number: Int, _ total: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.tour.step", defaultValue: "Step \(number) of \(total)", bundle: L10n.bundle)
  }
  /// Under the dots: how far the tour is, "4 of 12".
  public static func count(_ number: Int, _ total: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.tour.count", defaultValue: "\(number) of \(total)", bundle: L10n.bundle)
  }
  /// The tour's bar at the bottom, for VoiceOver.
  public static var controls: LocalizedStringResource {
    LocalizedStringResource("kit.tour.controls", defaultValue: "Tour controls", bundle: L10n.bundle)
  }
  /// The Mac's keys, under the tour's bar.
  public static var keys: LocalizedStringResource {
    LocalizedStringResource("kit.tour.keys", defaultValue: "Esc hold to end · ← → back · next", bundle: L10n.bundle)
  }
  /// The toast after the tour, however it ended: the screens show the bot's own data again.
  public static var dataBack: LocalizedStringResource {
    LocalizedStringResource("kit.tour.dataBack", defaultValue: "Tour ended · your own data is back",
      bundle: L10n.bundle)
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
  /// The same row for someone who has not seen the tour here.
  public static var take: LocalizedStringResource {
    LocalizedStringResource("kit.tour.take", defaultValue: "Take the tour", bundle: L10n.bundle)
  }
}
