import Foundation
import Observation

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
    case .control: [.botControl]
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
  /// it shows on (`title(regular:)`).
  public func message(regular: Bool) -> LocalizedStringResource? {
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
  /// The shown day's button with its arrows.
  case daySwitch
  /// Close all, on the positions screen.
  case closePositions
  /// A screen's own tab or sidebar row.
  case tab(TourScreen)
  case chart
  /// Settings' trading mode, broker and limits.
  case settings
  /// Settings' notifications and Live Activity.
  case alerts
  /// The headline at the top, where a problem shows first.
  case headline
}

/// The first-run tour: which tip shows, where its targets are on screen, and whether this device
/// has seen it. It starts once, on the first screens after sign-in, and again from Settings ›
/// Help; End tour or the last tip's Done end it and keep it from starting again. It only reads
/// and moves between screens: it sends nothing and never blocks the bot. One per app run
/// (`Container.tour`).
@MainActor
@Observable
public final class Tour {
  /// UserDefaults key: the tour was finished or skipped on this device.
  static let seenKey = "tourSeen"
  /// UserDefaults key, set to NO as a launch argument by the UI tests (`-showTour NO`), that keeps
  /// the tour off a run nobody answers.
  public static let showsKey = "showTour"

  /// The tip on screen; nil while the tour does not run.
  public private(set) var step: TourStep?
  /// The current tip's targets on screen, in the window's coordinates.
  public private(set) var frames: [TourTarget: CGRect] = [:]
  /// How many times the tour ended, finished or skipped, or interrupted and then the screen freed:
  /// what waited for it (the notifications screen) follows a change.
  public private(set) var endings = 0
  /// How many times the tour was ended before its last tip (End tour): the tip host shows where
  /// to find it again after a change.
  public private(set) var endedEarly = 0
  /// What more urgent holds the screen now: the tour goes at once and a first start waits until
  /// the screen is free (`hold(_:_:)`).
  @ObservationIgnored private var holds: Set<TourHold> = []
  /// The first start came while the screen was held.
  @ObservationIgnored private var waiting = false
  /// A hold ended the tour: what waited for it follows once nothing holds the screen.
  @ObservationIgnored private var interrupted = false
  /// Every marked target's last frame, kept while the tour does not run so that a tip finds its
  /// target at once. Not observed: a scroll moves these on every frame.
  @ObservationIgnored private var latest: [TourTarget: [UUID: CGRect]] = [:]
  /// Where the tour's controls stand: the shown screen's room above its tab bar and below its
  /// edge, in the window's coordinates (`reportRoom`); nil where no screen marks one, and the
  /// controls keep to the window. Changes only when the window does.
  public private(set) var room: CGRect?
  /// Where the screen is free of the tour's own controls, for a screen that scrolls its target
  /// into view (`TourClearance`); the tour layer keeps it. Not observed: read when scrolling.
  @ObservationIgnored public var clearance = TourClearance()
  /// Where the lit target will rest, in the window's coordinates, while the screen scrolling it
  /// into view still moves it there (`land(_:by:)`); nil once it rests. The tip goes there
  /// at once and keeps the side it has there, rather than following the target on its way.
  public private(set) var landing: CGRect?
  /// The scroll view that set `landing`: only it clears it.
  @ObservationIgnored private var lander: UUID?
  /// The scroll view each target is drawn in (`report`), by its id: the one that scrolls it.
  @ObservationIgnored private var scrollers: [TourTarget: UUID] = [:]
  /// The view carrying the scroll id of each target drawn in parts (`reportAnchor`; a whole
  /// target carries its own), by the view that reported it, in the window's coordinates. Not
  /// observed: a scroll moves these on every frame.
  @ObservationIgnored private var anchors: [TourTarget: (mark: UUID, frame: CGRect)] = [:]
  /// Every marked room, the last reported last: the room shown is that one's.
  @ObservationIgnored private var rooms: [(mark: UUID, frame: CGRect)] = []
  @ObservationIgnored private let enabled: Bool
  @ObservationIgnored private let defaults: UserDefaults

  /// `enabled` false: the tour never starts on its own (UI tests).
  public init(enabled: Bool, defaults: UserDefaults = .standard) {
    self.enabled = enabled
    self.defaults = defaults
  }

  /// Whether this run may start the tour on its own: not when the UI tests turned it off.
  public static var showsOnThisRun: Bool {
    let defaults = UserDefaults.standard
    return defaults.object(forKey: showsKey) == nil || defaults.bool(forKey: showsKey)
  }

  /// The tour was finished or skipped on this device.
  public var seen: Bool { defaults.bool(forKey: Self.seenKey) }

  /// The tour runs.
  public var running: Bool { step != nil }

  /// The screens show for the first time after sign-in: starts the tour unless this device has
  /// seen it, or once the screen is no longer held. True when it started or waits to start: what
  /// follows the tour waits for `endings`.
  @discardableResult
  public func screensShown() -> Bool {
    guard enabled, !seen, step == nil, !waiting else { return false }
    if !holds.isEmpty {
      waiting = true
    } else {
      show(.paper)
    }
    return true
  }

  /// The screen is held, or freed, for `reason`.
  public func hold(_ reason: TourHold, _ on: Bool) {
    let wasHeld = !holds.isEmpty
    if on { holds.insert(reason) } else { holds.remove(reason) }
    if !wasHeld, !holds.isEmpty {
      interrupt()
    } else if wasHeld, holds.isEmpty {
      if waiting {
        waiting = false
        show(.paper)
      } else if interrupted {
        interrupted = false
        endings += 1
      }
    }
  }

  /// Settings › Help › Show the tour again: from the first tip, seen or not.
  public func replay() {
    guard holds.isEmpty else { return }
    show(.paper)
  }

  /// Next, or Done on the last tip.
  public func next() {
    guard let step else { return }
    if let next = step.next { show(next) } else { end() }
  }

  /// Back to the tip before; nothing on the first.
  public func back() {
    guard let previous = step?.previous else { return }
    show(previous)
  }

  /// End tour: ends it here, before its last tip, and it does not start again on its own.
  public func skip() {
    guard step != nil else { return }
    end()
    endedEarly += 1
  }

  /// Something more urgent took the screen (`hold(_:_:)`): the tour goes at once and is not counted as
  /// seen, so it starts again on the next first screens; what waited for it follows once the
  /// screen is free.
  private func interrupt() {
    guard step != nil else { return }
    step = nil
    frames = [:]
    rest()
    interrupted = true
  }

  /// Where a marked target is on screen, in the window's coordinates, as the view `mark` drew it.
  /// A target can be drawn by several views. Copies of one view (each tab has its own tab bar,
  /// kept while its tab is hidden): the last to report it owns it, never the area of all copies.
  /// Parts of one target (`part`: a form section's rows): it is lit as the area they cover.
  /// A view drawn with no area (a button that draws nothing without positions) is not there.
  /// `scroller`: the scroll view it is drawn in, which scrolls it into view (`scroller(of:)`).
  public func report(_ target: TourTarget, frame: CGRect, mark: UUID, part: Bool = false, scroller: UUID? = nil) {
    guard frame.width > 0, frame.height > 0 else {
      gone(target, mark: mark)
      return
    }
    scrollers[target] = scroller
    if part {
      latest[target, default: [:]][mark] = frame
    } else {
      latest[target] = [mark: frame]
    }
    update(target)
  }

  /// The scroll view that `target` was last drawn in; nil where none scrolls it.
  public func scroller(of target: TourTarget) -> UUID? { scrollers[target] }

  /// The scroll view `scroller` moves the lit target to rest at `frame`, or (nil) it rests where
  /// it is: the tip stands where the target will be. Another scroll view's nil changes nothing.
  public func land(_ frame: CGRect?, by scroller: UUID) {
    guard frame != nil || lander == scroller else { return }
    lander = frame == nil ? nil : scroller
    if landing != frame { landing = frame }
  }

  /// The view `mark` that drew `target` left the screen; other views drawing it keep it.
  public func gone(_ target: TourTarget, mark: UUID) {
    guard latest[target]?.removeValue(forKey: mark) != nil else { return }
    if latest[target]?.isEmpty == true { latest[target] = nil }
    update(target)
  }

  /// The view `mark`, which carries `target`'s scroll id, is at `frame`: a screen scrolling to the
  /// target moves this view.
  public func reportAnchor(_ target: TourTarget, frame: CGRect, mark: UUID) {
    anchors[target] = (mark, frame)
  }

  /// The view `mark` carrying `target`'s scroll id left the screen.
  public func anchorGone(_ target: TourTarget, mark: UUID) {
    if anchors[target]?.mark == mark { anchors[target] = nil }
  }

  /// Where the view carrying the scroll id of `target`, drawn in parts, is; nil for a whole target
  /// (it carries its own) and when none is on screen.
  public func anchor(_ target: TourTarget) -> CGRect? { anchors[target]?.frame }

  /// The screen marked `mark` has `frame` as the room for the tour's controls: the last screen to
  /// report its room owns it, until it leaves and the one before it does again.
  public func reportRoom(_ frame: CGRect, mark: UUID) {
    guard frame.width > 0, frame.height > 0 else {
      roomGone(mark: mark)
      return
    }
    rooms.removeAll { $0.mark == mark }
    rooms.append((mark, frame))
    showRoom()
  }

  /// The screen marked `mark` left: its room is no longer the controls'.
  public func roomGone(mark: UUID) {
    rooms.removeAll { $0.mark == mark }
    showRoom()
  }

  private func showRoom() {
    let shown = rooms.last?.frame
    if room != shown { room = shown }
  }

  /// The area every view drawing `target` covers; nil when none does.
  private func covered(_ target: TourTarget) -> CGRect? {
    latest[target]?.values.reduce(nil) { area, frame in area?.union(frame) ?? frame }
  }

  /// The current tip's frame of `target` follows its views.
  private func update(_ target: TourTarget) {
    guard let step, step.targets.contains(target) else { return }
    let area = covered(target)
    if frames[target] != area { frames[target] = area }
  }

  /// The frame the current tip points at: its first target that is on screen.
  public var spot: CGRect? {
    step?.targets.lazy.compactMap { self.frames[$0] }.first
  }

  private func show(_ next: TourStep) {
    frames = Dictionary(uniqueKeysWithValues: next.targets.compactMap { target in covered(target).map { (target, $0) } })
    rest()
    step = next
  }

  /// No target is on its way: a new tip's screen sets its own landing.
  private func rest() {
    landing = nil
    lander = nil
  }

  private func end() {
    step = nil
    frames = [:]
    rest()
    defaults.set(true, forKey: Self.seenKey)
    endings += 1
  }
}

/// Where the tour's controls leave a screen free, in the window's coordinates: what a screen
/// scrolling its target into view keeps the lit area clear of.
public struct TourClearance: Equatable, Sendable {
  /// The lowest the lit area may reach: the bar's top less its margin; nil until the bar is drawn.
  public var floor: CGFloat?
  /// The room the tip takes above or below the lit area: its height and its arrow's reach.
  public var tip: CGFloat = 0

  public init(floor: CGFloat? = nil, tip: CGFloat = 0) {
    self.floor = floor
    self.tip = tip
  }
}
