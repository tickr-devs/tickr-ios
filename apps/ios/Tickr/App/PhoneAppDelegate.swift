import ActivityKit
import os
import TickrKit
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
    LiveActivityTokens.watch(Container.shared.pushRegistrar())
    SystemRefreshIndicator.hide()
    return true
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
/// it itself when it comes to the front, with the content the bot last pushed (`restore`), so it
/// shows as soon as the app goes away; its update token then takes the bot's next pushes. The
/// push-to-start token also goes again, so the bot starts it if the app could not. It keeps one
/// activity: a new one ends any other.
@MainActor
enum LiveActivityTokens {
  /// Reports every such token to `registrar` while the app runs.
  static func watch(_ registrar: PushRegistrar) {
    current(registrar)
    Task {
      for await token in Activity<TickrActivityAttributes>.pushToStartTokenUpdates {
        registrar.received(token, kind: .activityStart)
      }
    }
    Task {
      for activity in Activity<TickrActivityAttributes>.activities { follow(activity, registrar) }
      for await activity in Activity<TickrActivityAttributes>.activityUpdates {
        follow(activity, registrar)
        for other in Activity<TickrActivityAttributes>.activities where other.id != activity.id {
          await other.end(nil, dismissalPolicy: .immediate)
        }
      }
    }
  }

  /// Reports the push-to-start token the system holds now. `pushToStartTokenUpdates` may yield a
  /// token only once after install, so a run that ended before reaching the bot would lose it;
  /// the registrar sends a token it already sent to the same address only once, unless no
  /// activity shows on the phone: then it goes again, so the bot sees it registered after its
  /// last start and starts the day's activity again.
  static func current(_ registrar: PushRegistrar) {
    guard let token = Activity<TickrActivityAttributes>.pushToStartToken else { return }
    if !showing { registrar.forget(.activityStart) }
    registrar.received(token, kind: .activityStart)
  }

  /// Starts the bot's live activity on this phone when none shows here: the content the bot
  /// last pushed, read from `endpoint` (never the demo day's). A read or a start that fails is
  /// recorded in the diagnostics log; the bot's own start is the fallback. A read cancelled
  /// because the app left the front is no failure and is not recorded.
  static func restore(_ endpoint: APIClient.Endpoint) async {
    guard !DemoDay.isDemo(endpoint.baseURL), !showing, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
    do {
      let live = try await Container.shared.apiClient(endpoint).liveActivity()
      guard let content = live.shown, !showing else { return }
      // Stale once its age passes what the card can show; one whose status is older starts stale.
      let shown = ActivityContent(state: content, staleDate: content.latestStaleDate)
      _ = try Activity.request(attributes: TickrActivityAttributes(), content: shown, pushType: .token)
    } catch {
      if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled { return }
      log.error("\(Self.restoreFailed, privacy: .public) \(error.localizedDescription, privacy: .public)")
    }
  }

  /// Whether an activity shows on this phone now (live or stale, not ended).
  private static var showing: Bool {
    Activity<TickrActivityAttributes>.activities.contains {
      $0.activityState == .active || $0.activityState == .stale
    }
  }

  /// Recorded when `restore` could not read or start the activity.
  static let restoreFailed = "live-activity-restore"
  private static let log = Logger(subsystem: ApiText.diagnosticsSubsystem, category: restoreFailed)

  /// Reports `activity`'s update token, and each new one, until it ends.
  private static func follow(_ activity: Activity<TickrActivityAttributes>, _ registrar: PushRegistrar) {
    Task {
      for await token in activity.pushTokenUpdates {
        registrar.received(token, kind: .activityUpdate)
      }
    }
  }
}
