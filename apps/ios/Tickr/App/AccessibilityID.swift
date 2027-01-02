/// Accessibility identifiers of the controls the UI tests tap. They never reach a person, so the
/// tests can walk every screen in any language. Keep in step with
/// `Tests/TickrUITests/ScreenTourUITests.swift`.
enum AccessibilityID {
  /// The pill of a bot that is down with positions open, on every tab but Home, and on Risk.
  static let botDown = "botDown.pill"
  /// Settings' Stop bot, which opens the bot-control sheet.
  static let botControl = "settings.botControl"
  /// Pause new entries (or Resume entries) in the bot-control sheet and in Settings' Bot card.
  static let entriesCard = "botControl.entries"
  /// Home toolbar link to Settings.
  static let settings = "home.settings"
  /// Header of the Home Live flow card, the link to Risk.
  static let risk = "home.risk"
  /// Cancel button of the bot-control sheet.
  static let botControlCancel = "botControl.cancel"
  /// Stop bot in the bot-control sheet while positions are open, and the two answers it offers.
  static let botControlStop = "botControl.stop"
  static let stopCloseAndStop = "botControl.closeAndStop"
  static let stopLeaveOpen = "botControl.leaveOpen"
  /// The command notice floating at the top of the screen.
  static let notice = "notice"
  /// Activity's unavailable state of a picked past day whose trades could not be read.
  static let dayUnavailable = "activity.dayUnavailable"
  /// The tab bar's buttons.
  static let tabHome = "tab.home"
  static let tabPositions = "tab.positions"
  static let tabChart = "tab.chart"
  static let tabActivity = "tab.activity"
  static let tabLab = "tab.lab"
  /// The Backtest's link to the Model lab.
  static let modelLab = "backtest.modelLab"
  /// A pushed screen's own back button ("‹ Home").
  static let back = "nav.back"
  /// Each pane chip of Activity (Trades, Not taken, Journal).
  static let activitySection = "activity.section"
  /// Home's funnel row, the button that opens the "Funnel today" sheet.
  static let funnel = "home.funnel"
  /// Each stage's bar in the "Funnel today" sheet (its symbols, or the broker check's detail).
  static let funnelStage = "funnel.stage"
  /// Home's day capsule ("Today ▾"), the button that opens the day sheet.
  static let daySwitch = "home.daySwitch"
  /// A recorded day's headline, which leads back to today.
  static let backToToday = "home.backToToday"
  /// The button on the chart that opens it on the whole screen.
  static let chartExpand = "chart.expand"
}
