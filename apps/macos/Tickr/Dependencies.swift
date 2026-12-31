import Foundation
import TickrKit

/// What the macOS app resolves through Factory, next to the shared services in TickrKit
/// (Dependencies.swift there). Views read the model from the SwiftUI environment; the model gets
/// its services from the container.
extension Container {
  /// The one model behind every window and the menu bar, pointed at the bot with this Mac's
  /// sign-in (`SignInState`), or at the demo day the app carries when its switch was left on.
  @MainActor
  var appModel: Factory<AppModel> {
    self {
      AppModel(baseURL: Defaults.baseURL(), signedIn: self.signInState().signedIn,
        demoDay: UserDefaults.standard.bool(forKey: Defaults.demoDay))
    }
    .singleton
  }

  /// The Chart's bars and decisions, shared by the Chart screen and the window's decisions
  /// inspector.
  @MainActor
  var chartModel: Factory<ChartModel> {
    self { ChartModel() }.singleton
  }

  /// The second of the Chart's two charts, with candles of its own; it stays open while another
  /// screen is shown.
  @MainActor
  var secondChart: Factory<SecondChart> {
    self { SecondChart(chart: ChartModel(liveOwner: ChartModel.secondLiveOwner)) }.singleton
  }
}

extension Container {
  /// Whether this device shows the bot's notifications, and when the app asks for them
  /// (`NotificationsAsk`): one per app run, for the Mac, the iPhone and the iPad alike.
  @MainActor
  public var notificationPermission: Factory<NotificationPermission> {
    self { NotificationPermission(enabled: NotificationPermission.asksOnThisRun) }.singleton
  }

  /// The devices signed in to the account: one list per app run, which each screen that shows it
  /// reads again, so a screen opened again starts with what was read.
  @MainActor
  public var signedInDevices: Factory<SignedInDevices> {
    self { SignedInDevices() }.cached
  }

  /// Newer versions of this app (`AppUpdates`): one per app run, for the Mac, the iPhone and the
  /// iPad alike, so the Overview card and Settings agree.
  @MainActor
  public var appUpdates: Factory<AppUpdates> {
    self { AppUpdates(build: .main) }.singleton
  }

  /// A recovery of the account started by email, and its cancel from this device: one per app run,
  /// read whenever the app comes to the front signed in.
  @MainActor
  public var accountRecoveryCancel: Factory<AccountRecoveryCancel> {
    self { AccountRecoveryCancel { Container.shared.accountSignIn(SignInDevice.current.client) } }.singleton
  }

  /// The system's passkey sheet for the sign-in (`SystemPasskeySheet`); tests answer it.
  @MainActor
  var passkeySheet: Factory<any PasskeySheet> {
    self { SystemPasskeySheet() }
  }
}
