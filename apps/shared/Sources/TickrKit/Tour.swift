import CryptoKit
import Foundation
import Observation

/// The first-run tour: which tip shows, where its targets are on screen, and whether this device
/// has seen it. It starts once, on the first screens after sign-in or when the demo day first
/// opens, signed in or not, and again from Settings › Help; End tour or the last tip's Done end it
/// and keep it from starting again. It only reads and moves between screens: it sends nothing and
/// never blocks the bot. One per app run (`Container.tour`).
@MainActor
@Observable
public final class Tour {
  /// UserDefaults key: the tour was finished or skipped on this device.
  static let seenKey = "tourSeen"
  /// UserDefaults key: the account the tour was seen under on this device, as a digest of its email
  /// (`digest(_:)`), so the address does not stay after signing out. Absent for a mark made without
  /// an account.
  static let seenAccountKey = "tourSeenAccount"
  /// UserDefaults key, set to NO as a launch argument by the UI tests (`-showTour NO`), that keeps
  /// the tour off a run nobody answers.
  public static let showsKey = "showTour"

  /// The tip on screen; nil while the tour does not run.
  public private(set) var step: TourStep?
  /// The screen the tips show on: the new tip's, once the last tip has faded where it stood
  /// (`screenDelay`), so that it fades before the screen changes under it; nil while the tour does
  /// not run. The screens follow this rather than the tip.
  public private(set) var screen: TourScreen?
  /// How long after a new tip the screen changes: once the last tip's fade where it stands has
  /// been drawn to its end (the tour's layer sets it).
  @ObservationIgnored public var screenDelay: Duration = .zero
  /// The screen change waiting for the last tip to fade.
  @ObservationIgnored private var opening: Task<Void, Never>?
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
  /// A new tip's screen is still putting its target in place (a pushed screen sliding in, a form
  /// sizing its rows, a scroll): the light stays on `held`, the last tip's target, and the new tip
  /// waits, until the tour layer sees the new target hold still (`settled()`); then the light moves
  /// once and the new tip shows.
  public private(set) var settling = false
  /// The last tip's lit target while `settling`, in the window's coordinates: it follows that
  /// target's views, so a scroll moves it with the content rather than leave it over what scrolls
  /// under it; nil where the last tip had none.
  public private(set) var held: CGRect?
  /// The target `held` follows.
  @ObservationIgnored private var heldTarget: TourTarget?
  /// The bar's room kept while `settling`: a screen sliding out moves and narrows its room, and the
  /// room of the screen it leaves for comes only once it is gone.
  public private(set) var heldRoom: CGRect?
  /// The screen of the tip whose lit area is `held`: kept for the whole settle, through any steps
  /// taken during it, so that the held area is never drawn over another screen.
  public private(set) var heldScreen: TourScreen?
  /// The screen shown left `heldScreen` during the settle, even if it has come back since: the
  /// held area may have been drawn over another screen, and a screen moved in or out.
  public private(set) var screenLeft = false
  /// Settings showed during the settle: it slides in or out (pushed or in a sheet).
  @ObservationIgnored private var settingsShown = false
  /// The view carrying the scroll id of each target drawn in parts (`reportAnchor`; a whole
  /// target carries its own), by the view that reported it, in the window's coordinates. Not
  /// observed: a scroll moves these on every frame.
  @ObservationIgnored private var anchors: [TourTarget: (mark: UUID, frame: CGRect)] = [:]
  /// Every marked room, the last reported last: the room shown is that one's.
  @ObservationIgnored private var rooms: [(mark: UUID, frame: CGRect)] = []
  @ObservationIgnored private let enabled: Bool
  @ObservationIgnored private let defaults: UserDefaults
  /// The account signed in now; nil without one.
  @ObservationIgnored let account: @MainActor () -> SignedInAccount?
  /// The sign-in the tour was seen under when it has no email to name it: only while the app runs,
  /// as after another launch the mark may be another account's.
  @ObservationIgnored private var seenIn: SignedInAccount?

  /// `enabled` false: the tour never starts on its own (UI tests).
  public init(
    enabled: Bool, defaults: UserDefaults = .standard,
    account: @escaping @MainActor () -> SignedInAccount? = { nil }
  ) {
    self.enabled = enabled
    self.defaults = defaults
    self.account = account
  }

  /// Whether this run may start the tour on its own: not when the UI tests turned it off.
  public static var showsOnThisRun: Bool {
    let defaults = UserDefaults.standard
    return defaults.object(forKey: showsKey) == nil || defaults.bool(forKey: showsKey)
  }

  /// The tour was finished or skipped on this device. One seen under another account does not
  /// count for the account signed in now.
  public var seen: Bool {
    guard defaults.bool(forKey: Self.seenKey) else { return false }
    guard let name, let marked = defaults.string(forKey: Self.seenAccountKey) else { return true }
    return marked == name
  }

  /// The account signed in now has seen the tour on this device: only this mark is the account's
  /// own, a mark without an account may be anyone's.
  var seenByAccount: Bool {
    guard let account = self.account(), defaults.bool(forKey: Self.seenKey) else { return false }
    guard let name else { return seenIn == account }
    return defaults.string(forKey: Self.seenAccountKey) == name
  }

  /// The account signed in now as the mark names it; nil without its email.
  private var name: String? { account()?.email.map(Self.digest) }

  private static func digest(_ email: String) -> String {
    Data(SHA256.hash(data: Data(email.lowercased().utf8))).base64EncodedString()
  }

  private func markSeen() {
    defaults.set(true, forKey: Self.seenKey)
    defaults.set(name, forKey: Self.seenAccountKey)
    seenIn = account()
  }

  /// The account has seen the tour on another device: this one counts it seen, and a first start
  /// still waiting does not come. A tour already on screen goes on.
  func seenOnAccount() {
    markSeen()
    guard waiting else { return }
    waiting = false
    endings += 1
  }

  /// The tour runs.
  public var running: Bool { step != nil }

  /// The screens show after sign-in, or the demo day opens: starts the tour unless it was `seen` here,
  /// or once the screen is no longer held. True when it started or waits to start: what follows the
  /// tour waits for `endings`.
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
    settled()
    open(nil)
    interrupted = true
  }

  /// Where a marked target is on screen, in the window's coordinates, as the view `mark` drew it.
  /// A target can be drawn by several views. Copies of one view (each tab has its own tab bar,
  /// kept while its tab is hidden): the last to report it owns it, never the area of all copies.
  /// Parts of one target (`part`: a form section's rows): it is lit as the area they cover.
  /// A view drawn with no area (a button that draws nothing without positions) is not there.
  public func report(_ target: TourTarget, frame: CGRect, mark: UUID, part: Bool = false) {
    guard frame.width > 0, frame.height > 0 else {
      gone(target, mark: mark)
      return
    }
    if part {
      latest[target, default: [:]][mark] = frame
    } else {
      latest[target] = [mark: frame]
    }
    update(target)
  }

  /// The new tip's target holds still, or waited long enough: the lit area and the tip go to it.
  public func settled() {
    settling = false
    held = nil
    heldTarget = nil
    heldRoom = nil
    heldScreen = nil
    screenLeft = false
    settingsShown = false
  }

  /// The new tip settles on another screen than the one `held` was lit on: that place shows
  /// something else now, so nothing is lit until the new target settles.
  /// Also after a step out and back within the settle, once the screen shown has left.
  public var heldElsewhere: Bool { settling && (screenLeft || heldScreen != step?.screen) }

  /// The screen change being settled slides a screen in or out (Settings, pushed or in a sheet)
  /// rather than switching tabs, which shows the new screen at once.
  public var slides: Bool {
    heldElsewhere && (heldScreen == .settings || step?.screen == .settings || settingsShown)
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
  /// `moved`: the screen only moved or resized (a screen sliding out under a pushed one): it keeps
  /// its place among the rooms, and takes the bar only if it reports for the first time.
  public func reportRoom(_ frame: CGRect, mark: UUID, moved: Bool = false) {
    guard frame.width > 0, frame.height > 0 else {
      roomGone(mark: mark)
      return
    }
    if moved, let index = rooms.firstIndex(where: { $0.mark == mark }) {
      rooms[index].frame = frame
    } else {
      rooms.removeAll { $0.mark == mark }
      rooms.append((mark, frame))
    }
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

  /// The current tip's frame of `target` follows its views, and so does the held area.
  private func update(_ target: TourTarget) {
    // Where its views leave, the held area stays where they were last drawn.
    if settling, target == heldTarget, let area = covered(target), held != area { held = area }
    guard let step, step.targets.contains(target) else { return }
    let area = covered(target)
    if frames[target] != area { frames[target] = area }
  }

  /// The frame the current tip points at: its first target that is on screen.
  public var spot: CGRect? {
    step?.targets.lazy.compactMap { self.frames[$0] }.first
  }

  private func show(_ next: TourStep) {
    // From one tip to the next the lit area waits where it was; the first tip goes straight to its
    // target. Steps taken while one still settles keep the first lit area.
    if !settling {
      heldTarget = step?.targets.first { frames[$0] != nil }
      held = spot
      heldRoom = room
      heldScreen = step?.screen
    }
    // The same tip shown again (Show the Tour on its first tip) has nothing to settle: no screen
    // changes and no target moves, so a wait would never end.
    settling = settling || (step != nil && step != next)
    frames = Dictionary(uniqueKeysWithValues: next.targets.compactMap { target in covered(target).map { (target, $0) } })
    step = next
    open(next.screen)
  }

  /// Shows `next`, after the last tip has faded where the screen changes.
  private func open(_ next: TourScreen?) {
    opening?.cancel()
    opening = nil
    guard let shown = screen, next != nil, shown != next, screenDelay > .zero else {
      show(screen: next)
      return
    }
    let delay = screenDelay
    opening = Task { [weak self] in
      try? await Task.sleep(for: delay)
      guard !Task.isCancelled else { return }
      self?.show(screen: next)
    }
  }

  /// The screens follow `next`; a settle remembers that the screen left the held area's, and
  /// that Settings showed.
  private func show(screen next: TourScreen?) {
    screen = next
    guard settling, let next else { return }
    if next != heldScreen { screenLeft = true }
    if next == .settings { settingsShown = true }
  }

  private func end() {
    step = nil
    frames = [:]
    settled()
    open(nil)
    markSeen()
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
