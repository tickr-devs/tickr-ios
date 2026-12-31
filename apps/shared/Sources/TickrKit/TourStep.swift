import Foundation

/// One tip of the first-run tour (mockup page "common", board TourSpec): twelve tips on the real
/// screens, each pointing at one thing, in the order a trading day is read.
public enum TourStep: Int, CaseIterable, Sendable {
  case paper = 1, today, funnel, position, control, days, close, activity, chart, settings, alerts, problems

  /// How many tips the tour has.
  public static var count: Int { allCases.count }

  /// The tip's place in the tour, counted from 1.
  public var number: Int { rawValue }

  /// The tip after this one; nil after the last.
  public var next: TourStep? { TourStep(rawValue: rawValue + 1) }

  /// The tip before this one; nil before the first.
  public var previous: TourStep? { TourStep(rawValue: rawValue - 1) }

  /// The screen the tip shows on: the tour opens it before the tip appears.
  public var screen: TourScreen {
    switch self {
    case .close: .positions
    case .activity: .activity
    case .chart: .chart
    case .settings, .alerts: .settings
    case .paper, .today, .funnel, .position, .control, .days, .problems: .home
    }
  }

  /// What the tip points at, best first: the first of them on screen is lit; with none on screen
  /// the tip stands in the middle with no arrow (a target the day lacks).
  public var targets: [TourTarget] {
    switch self {
    case .paper: [.environment]
    case .today: [.dayResult]
    case .funnel: [.funnel]
    case .position: [.position]
    // On an iPhone the bot controls are in Settings: the tip points at Home's gear.
    case .control: [.botControl, .settingsButton]
    case .days: [.daySwitch]
    case .close: [.closePositions, .position, .tab(.positions)]
    case .activity: [.tab(.activity)]
    case .chart: [.chart, .tab(.chart)]
    case .settings: [.settings]
    case .alerts: [.alerts]
    case .problems: [.headline]
    }
  }

  /// The tip's title; `regular` on the Mac's screens (the Mac, an iPad), which step between days
  /// with arrows instead of a swipe. The Mac has no Live Activity.
  public func title(regular: Bool) -> LocalizedStringResource {
    switch self {
    case .days where regular: return L10n.tourDaysRegular
    #if os(macOS)
    case .alerts: return L10n.tourAlertsMac
    #endif
    default: return title
    }
  }

  /// The tip's sentence under its title, where the design gives one, in the words of the screens
  /// it shows on (`title(regular:)`). `dataBack` false: the demo day stays after the tour, so no tip
  /// promises the bot's own data.
  public func message(regular: Bool, dataBack: Bool = true) -> LocalizedStringResource? {
    if self == .paper, !dataBack { return L10n.tourPaperDemoLine }
    #if os(macOS)
    if self == .alerts { return L10n.tourAlertsMacLine }
    if self == .settings { return L10n.tourSettingsMacLine }
    #endif
    return message
  }

  /// How many tips come after this one.
  public var left: Int { TourStep.count - number }

  /// The tip's title on the iPhone.
  var title: LocalizedStringResource {
    switch self {
    case .paper: L10n.tourPaper
    case .today: L10n.tourToday
    case .funnel: L10n.tourFunnel
    case .position: L10n.tourPosition
    case .control: L10n.tourControl
    case .days: L10n.tourDays
    case .close: L10n.tourClose
    case .activity: L10n.tourActivity
    case .chart: L10n.tourChart
    case .settings: L10n.tourSettings
    case .problems: L10n.tourProblems
    case .alerts: L10n.tourAlerts
    }
  }

  /// The tip's sentence on the iPhone. Its strong words (Markdown `**…**`) are a warning (the
  /// first tip's: the tour shows the demo day).
  var message: LocalizedStringResource? {
    switch self {
    case .paper: L10n.tourPaperLine
    case .today: L10n.tourTodayLine
    case .position: L10n.tourPositionLine
    case .control: L10n.tourControlLine
    case .activity: L10n.tourActivityLine
    case .settings: L10n.tourSettingsLine
    case .alerts: L10n.tourAlertsLine
    case .problems: L10n.tourProblemsLine
    case .funnel, .days, .close, .chart: nil
    }
  }
}

extension TourStep: Comparable {
  /// Earlier in the tour.
  public static func < (lhs: TourStep, rhs: TourStep) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// The screen a tip shows on.
public enum TourScreen: Sendable {
  case home, positions, activity, chart
  /// Settings: the tour opens it for its tips and closes it after them (the Mac's Settings
  /// window, the iPad's sheet, the iPhone's pushed screen).
  case settings
}

/// What can take the screen from the tour.
public enum TourHold: Hashable, Sendable {
  /// The headline shows an alarm.
  case alarm
  /// The bot needs a newer app (Update required).
  case update
  /// The bot's own status shows an alarm while the tour shows the demo day (`TourWatch`).
  case botAlarm
  /// Whether the account has seen the tour is still being read (`TourAccount`).
  case account
}

/// A view a tip can point at; the screens mark each with `tourTarget(_:)` (TickrDesign).
public enum TourTarget: Hashable, Sendable {
  /// The Paper trading / Live trading badge.
  case environment
  /// The day's result: the ring, wins and losses, the free slots.
  case dayResult
  case funnel
  /// The first open position with its broker stop, or the card that says there is none.
  case position
  /// The pause and stop button.
  case botControl
  /// The gear that opens Settings, on the iPhone's Home.
  case settingsButton
  /// The shown day's button with its arrows.
  case daySwitch
  /// Close all, on the positions screen.
  case closePositions
  /// A screen's own tab or sidebar row.
  case tab(TourScreen)
  case chart
  /// Settings' Trading mode card.
  case settings
  /// Settings' notifications and Live Activity.
  case alerts
  /// The headline at the top, where a problem shows first.
  case headline

  /// Whether the view stands at the top of its screen: in the navigation bar or, in a Mac window too
  /// narrow for the day buttons there, in the header the content starts with. The content's top
  /// shows it either way.
  public var atTop: Bool { self == .settingsButton || self == .daySwitch }
}
