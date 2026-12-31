import ActivityKit
import os
import TickrKit
import TickrScreens
import UIKit

/// Hands the bot the phone's push tokens (APNs): TickrScreens' `NotificationPermission` asks to
/// show notifications and registers once allowed; the token it gets, and the Live Activity's
/// tokens (`LiveActivityTokens`), go to the bot through `PushRegistrar`. A failure is recorded in
/// the diagnostics log; the next launch or a new token tries again, never a loop.
@MainActor
final class PhoneAppDelegate: NSObject, UIApplicationDelegate {
  func application(
    _ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Also when iOS launches the app in the background for a Live Activity the bot started by
    // push: its update token goes to the bot at once, when this launch's connection is the bot's
    // own address with the kept sign-in (`PushRegistrar.launched`).
    let connection = Connection.load()
    Container.shared.pushRegistrar().launched(connection.url.map(connection.endpoint(for:)))
    // Without a sign-in nothing of the account stays on the Lock Screen or in Notification Center.
    let state = Container.shared.signInState()
    state.accountNeeded = connection.needsAccount
    state.clearsTraces { Self.clearTraces() }
    // Also at launch, for a sign-in that ended before, with the demo day on too.
    if state.accountGone { Self.clearTraces() }
    LiveActivityTokens.watch(Container.shared.pushRegistrar())
    SystemRefreshIndicator.hide()
    // Before any chart is built: which lines it draws until the person chooses.
    ChartKeys.registerDefaults(phone: UIDevice.current.userInterfaceIdiom == .phone)
    return true
  }

  /// Takes away what the system still shows of the account: the live card and the notifications.
  private static func clearTraces() {
    LiveActivityTokens.clear()
    NotificationPermission.signedOut()
  }

  func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
    Container.shared.pushRegistrar().received(deviceToken, kind: .alert)
  }

  func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
    Container.shared.pushRegistrar().failed(error, kind: .alert)
  }
}

/// The Live Activity's push tokens for the bot: the push-to-start token (the bot starts the
/// activity at the day's first fill) and the update token of each activity. With no activity on
/// the phone (swiped away, or ended by a reinstall) while the bot has one live, the app starts
/// it itself the moment it comes to the front, with the content the phone last had, corrected by
/// the bot's answer (`restore`), so it shows as soon as the app goes away; it listens on the live
/// card's broadcast channel when the bot names one (else its update token takes the bot's next
/// pushes). The push-to-start token also goes again, so the bot starts it if
/// the app could not. It keeps one activity: a new one ends any other, and at launch and each
/// time the app comes to the front every card but the newest live one goes (`keepOne`).
@MainActor
enum LiveActivityTokens {
  /// Reports every such token to `registrar` while the app runs.
  static func watch(_ registrar: PushRegistrar) {
    current(registrar, front: false)
    Task {
      for await token in Activity<TickrActivityAttributes>.pushToStartTokenUpdates {
        registrar.received(token, kind: .activityStart)
      }
    }
    Task {
      // `activityUpdates` may also yield an activity that was already there at launch: only one
      // not seen before is new and ends the others, so an older card never ends a fresh one.
      // Only the card `keepOne` keeps is followed, so its update token is the only one that goes
      // to the bot, which keeps one per phone: a token of a card that `keepOne` ends, sent after
      // the kept card's, would take the kept card's pushes. With no live card, an ended one listed
      // (ended while the app was not running) clears the kept content.
      var seen = Set<String>()
      // Without a sign-in no card is followed: those listed are being ended (`clear`).
      let gone = Container.shared.signInState().accountGone
      let kept = gone ? nil : keeperID()
      for activity in Activity<TickrActivityAttributes>.activities {
        seen.insert(activity.id)
        if activity.id == kept {
          follow(activity, registrar)
        } else if kept == nil, activity.activityState == .ended {
          UserDefaults.standard.removeObject(forKey: keptKey)
        }
      }
      for await activity in Activity<TickrActivityAttributes>.activityUpdates {
        guard seen.insert(activity.id).inserted else { continue }
        // A bot that did not hear the sign-out still starts cards here: the old account's go at once.
        if Container.shared.signInState().accountGone {
          await end([activity.id])
          continue
        }
        follow(activity, registrar)
        for other in Activity<TickrActivityAttributes>.activities where other.id != activity.id {
          await other.end(nil, dismissalPolicy: .immediate)
        }
      }
    }
  }

  /// Reports the push-to-start token the system holds now. `pushToStartTokenUpdates` may yield a
  /// token only once after install, so a run that ended before reaching the bot would lose it;
  /// the registrar sends a token it already sent to the same address only once, in this run or
  /// an earlier one, unless the app comes to the `front` with no activity on the phone: then it
  /// goes again, so the bot sees it registered after its last start and starts the day's
  /// activity again. A launch in the background (the bot's start wakes the app) never sends it
  /// again: the activity may not be listed yet, and the bot would start a second one.
  static func current(_ registrar: PushRegistrar, front: Bool) {
    keepOne()
    guard let token = Activity<TickrActivityAttributes>.pushToStartToken else { return }
    if front, !showing { registrar.forget(.activityStart) }
    registrar.received(token, kind: .activityStart)
  }

  /// Leaves one Tickr card on the phone when it shows more than one: the newest live one
  /// (`ContentState.keeper`). The others go at once, an ended one too, since iOS keeps an ended
  /// card on the Lock Screen for hours: a card iOS ended at its 8-hour limit, or one whose end the
  /// phone missed, would otherwise stand frozen beside the live one. Nothing goes while none is
  /// live.
  static func keepOne() {
    guard let kept = keeperID() else { return }
    // Ids, not activities: an activity is not Sendable, so the end looks each one up again.
    let others = Activity<TickrActivityAttributes>.activities.map(\.id).filter { $0 != kept }
    guard !others.isEmpty else { return }
    Task { await end(others) }
  }

  /// The sign-in ended: every card goes at once, with the content and the channel kept for `restore`.
  static func clear() {
    UserDefaults.standard.removeObject(forKey: keptKey)
    UserDefaults.standard.removeObject(forKey: keptChannelKey)
    let shown = Activity<TickrActivityAttributes>.activities.map(\.id)
    guard !shown.isEmpty else { return }
    Task { await end(shown) }
  }

  /// The id of the card `keepOne` keeps (`ContentState.keeper`); nil when none is live.
  private static func keeperID() -> String? {
    let listed = Activity<TickrActivityAttributes>.activities
    let keeper = TickrActivityAttributes.ContentState.keeper(of: listed.map {
      (ended: !live($0), content: $0.content.state)
    })
    return keeper.map { listed[$0].id }
  }

  /// Ends the activities with `ids` at once.
  private nonisolated static func end(_ ids: [String]) async {
    for activity in Activity<TickrActivityAttributes>.activities where ids.contains(activity.id) {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }

  /// Starts the bot's live activity on this phone when none shows here, the moment the app comes
  /// to the front: iOS starts one only while the app is in front, and a person who swiped the
  /// card away often opens the app for a second. So the card starts at once from the content the
  /// phone last had (`kept`), when that is under an hour old, and then the bot's answer from
  /// `endpoint` (never the demo day's) corrects it: its content, or the end when the bot shows
  /// none. The card listens on the bot's broadcast channel for this build's environment, kept
  /// from its last answer; when the answer names another channel than the card asked for and the
  /// app is still in front, a card on that channel replaces it (`LiveActivityRestoreStep`). With
  /// nothing kept the card starts on that answer, if the app is still in front. The
  /// read runs on after the app leaves the front, for the few seconds iOS gives it. A read or a
  /// start that fails is recorded in the diagnostics log; the bot's own start is the fallback.
  static func restore(_ endpoint: APIClient.Endpoint) {
    guard !DemoDay.isDemo(endpoint.baseURL), !showing, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
    let environment = Container.shared.pushRegistrar().environment
    let keptChannel = UserDefaults.standard.string(forKey: keptChannelKey)
    let started = kept(at: .now).flatMap { start($0, channel: keptChannel) }
    let run = BackgroundRun()
    Task {
      defer { run.end() }
      do {
        let live = try await Container.shared.apiClient(endpoint).liveActivity()
        // Signed out meanwhile: the answer is the old account's (`clear` ended the card).
        guard !endpoint.signedIn || Container.shared.signInState().signedIn else { return }
        let channel = live.channel(for: environment)
        UserDefaults.standard.set(channel, forKey: keptChannelKey)
        if let content = live.shown { keep(content) }
        let step = LiveActivityRestoreStep.after(
          started: started.map(\.requested), bot: channel, shown: live.shown != nil,
          front: UIApplication.shared.applicationState == .active, showing: showing)
        switch (step, started, live.shown) {
        case let (.restart, started?, content?):
          // The card listens where the bot does not push: a new one on the bot's channel first,
          // and the old one goes only once it stands, so a refused start keeps the old card.
          if start(content, channel: channel) != nil {
            await end([started.id])
          } else {
            await correct(started.id, to: content)
          }
        case let (.correct, started?, content), let (.restart, started?, content):
          await correct(started.id, to: content)
        case let (.start, _, content?):
          _ = start(content, channel: channel)
        default:
          break
        }
      } catch {
        log.error("\(Self.restoreFailed, privacy: .public) \(error.localizedDescription, privacy: .public)")
      }
    }
  }

  /// Brings the card `restore` started (`id`) to the bot's answer: `content`, or the end when the
  /// bot shows none.
  private nonisolated static func correct(_ id: String, to content: TickrActivityAttributes.ContentState?) async {
    guard let activity = Activity<TickrActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
    if let content {
      await activity.update(ActivityContent(state: content, staleDate: content.latestStaleDate))
    } else {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
  }

  /// A card `restore` started: its id (an activity is not Sendable, so later steps look it up
  /// again off the main actor) and the broadcast channel it asked for (nil: none), which it
  /// listens on unless iOS refused it (then its update token).
  struct Started: Sendable {
    let id: String
    let requested: String?
  }

  /// Starts an activity showing `content`, listening on broadcast `channel` when given, else on
  /// its update token; stale once its age passes what the card can show, so one whose status is
  /// older starts stale. A channel iOS refuses is recorded and the card starts on its update token
  /// instead. Nil, recorded, when iOS refuses it.
  private static func start(_ content: TickrActivityAttributes.ContentState, channel: String?) -> Started? {
    let shown = ActivityContent(state: content, staleDate: content.latestStaleDate)
    if let channel {
      do {
        let activity = try Activity.request(
          attributes: TickrActivityAttributes(), content: shown, pushType: .channel(channel))
        return Started(id: activity.id, requested: channel)
      } catch {
        log.error("\(Self.restoreFailed, privacy: .public) \(error.localizedDescription, privacy: .public)")
      }
    }
    do {
      let activity = try Activity.request(attributes: TickrActivityAttributes(), content: shown, pushType: .token)
      return Started(id: activity.id, requested: channel)
    } catch {
      log.error("\(Self.restoreFailed, privacy: .public) \(error.localizedDescription, privacy: .public)")
      return nil
    }
  }

  /// The content a swiped-away card starts again with (`ContentState.restorable`): from an
  /// activity iOS still lists that did not end (one swiped away keeps its last content), or the
  /// copy kept on each change and cleared when an activity ends.
  private static func kept(at now: Date) -> TickrActivityAttributes.ContentState? {
    let listed = Activity<TickrActivityAttributes>.activities.map {
      (ended: $0.activityState == .ended, content: $0.content.state)
    }
    let stored = UserDefaults.standard.data(forKey: keptKey).flatMap {
      try? JSONDecoder().decode(TickrActivityAttributes.ContentState.self, from: $0)
    }
    return TickrActivityAttributes.ContentState.restorable(listed: listed, stored: stored, at: now)
  }

  /// Keeps `content` as the newest the phone had, for `restore`.
  private static func keep(_ content: TickrActivityAttributes.ContentState) {
    guard let data = try? JSONEncoder().encode(content) else { return }
    UserDefaults.standard.set(data, forKey: keptKey)
  }

  /// UserDefaults key of the newest Live Activity content this phone had.
  static let keptKey = "liveActivityKept"
  /// UserDefaults key of the broadcast channel of the bot's live card, as its last answer named it
  /// for this build's environment: a card started before the answer listens there.
  static let keptChannelKey = "liveActivityKeptChannel"

  /// The few seconds iOS gives an app that left the front, asked for while `restore` reads.
  @MainActor
  private final class BackgroundRun {
    /// The background task's name.
    static let name = "live-activity-restore-read"
    private var id = UIBackgroundTaskIdentifier.invalid

    init() {
      id = UIApplication.shared.beginBackgroundTask(withName: Self.name) { [weak self] in
        self?.end()
      }
    }

    func end() {
      guard id != .invalid else { return }
      UIApplication.shared.endBackgroundTask(id)
      id = .invalid
    }
  }

  /// Whether `activity` shows now (live or stale, not ended).
  private static func live(_ activity: Activity<TickrActivityAttributes>) -> Bool {
    activity.activityState == .active || activity.activityState == .stale
  }

  /// Whether an activity shows on this phone now (live or stale, not ended).
  private static var showing: Bool {
    Activity<TickrActivityAttributes>.activities.contains(where: live)
  }

  /// Recorded when `restore` could not read or start the activity.
  static let restoreFailed = "live-activity-restore"
  private static let log = Logger(subsystem: ApiText.diagnosticsSubsystem, category: restoreFailed)

  /// Reports `activity`'s update token, and each new one, until it ends, and keeps its content
  /// until it ends.
  private static func follow(_ activity: Activity<TickrActivityAttributes>, _ registrar: PushRegistrar) {
    // Only a live card's content is kept: one that ended while the app was not running clears it.
    if activity.activityState == .ended { UserDefaults.standard.removeObject(forKey: keptKey) }
    if live(activity) { keep(activity.content.state) }
    Task {
      for await content in activity.contentUpdates where live(activity) { keep(content.state) }
    }
    // An end by the bot or the app passes through `.ended`; a swipe goes straight to
    // `.dismissed`, so only a swiped card's copy stays for `restore`. The app ending an extra card
    // (`keepOne`, a new card) leaves another live: that card's copy stays.
    Task {
      for await state in activity.activityStateUpdates where state == .ended && !showing {
        UserDefaults.standard.removeObject(forKey: keptKey)
      }
    }
    Task {
      for await token in activity.pushTokenUpdates {
        registrar.received(token, kind: .activityUpdate)
      }
    }
  }
}
