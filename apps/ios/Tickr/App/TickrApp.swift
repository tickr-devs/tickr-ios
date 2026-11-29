import SwiftUI
import TickrDesign
import TickrKit
import TickrScreens

@main
struct TickrApp: App {
  /// Registers for the bot's push and reports the tokens (PhoneAppDelegate.swift).
  @UIApplicationDelegateAdaptor(PhoneAppDelegate.self) private var appDelegate
  @State private var model = Container.shared.appModel()
  /// Until the opening animation has handed the launch screen over to Home.
  @State private var opening = true
  /// Until the wordmark's flight starts: Home's cards are held until then, and rise as it lands
  /// (`risesLead`), so Home's first update runs under the flight, not at its end.
  @State private var flying = false
  /// Until the flying mark has landed in Home's title: Home's own wordmark stays unseen until then.
  @State private var landed = false
  @Environment(\.scenePhase) private var scenePhase

  /// Applies a change of the opening with no animation: the landed wordmark and Home's cover each
  /// other exactly, so Home's shows and the flying one goes in a single frame each.
  private static func atOnce(_ change: () -> Void) {
    var transaction = Transaction()
    transaction.disablesAnimations = true
    withTransaction(transaction, change)
  }

  var body: some Scene {
    WindowGroup {
      PhoneSignInGate(opening: opening)
        .withoutScrollIndicators()
        .environment(\.risesHeld, !flying && !landed)
        .environment(\.risesLead, landed ? .zero : Tokens.Motion.launchFlySeconds)
        .environment(\.launchMarkHeld, !landed)
        .overlay {
          if opening {
            LaunchHandoff {
              Self.atOnce { flying = true }
            } landed: {
              Self.atOnce { landed = true }
            } finished: {
              Self.atOnce { opening = false }
            }
          }
        }
        .readFailureContext(model)
        .environment(model)
        .tint(Palette.info)
        // Live Activities may be turned on in Settings while the app is away.
        .onChange(of: scenePhase) { _, phase in
          if phase == .active { LiveActivityTokens.current(Container.shared.pushRegistrar()) }
        }
    }
  }
}

/// The app's screens once the phone is signed in with the bot, the sign-in until then (mockup
/// v174, boards IOSSignIn and IPadSignIn: the iPad takes the Mac's sign-in at touch sizes). The
/// demo day and a development address need no sign-in. The launch's opening lands on the
/// sign-in's wordmark when there is no sign-in, else on Home's.
private struct PhoneSignInGate: View {
  @Environment(AppModel.self) private var model
  @State private var state = Container.shared.signInState()
  @State private var notifications = Container.shared.notificationPermission()
  let opening: Bool

  /// Whether this is an iPad, where the screen is a sheet over the Mac's screens.
  private static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

  var body: some View {
    Group {
      if model.connection.needsSignIn {
        let device = SignInDevice.current
        SignInScreen(device: device, ended: state.ended, markShown: !opening) { centre in
          model.homeMarkCentre = centre
          model.homeMarkHeight = SignInScreen.markHeight(on: device)
        }
      } else {
        AdaptiveRoot()
      }
    }
    .onChange(of: state.signedIn) { _, signedIn in model.connection = model.connection.signedIn(signedIn) }
    // "Turn on notifications" (board PushAsk) comes once the screens show after the opening,
    // never while the app loads or the sign-in shows: the iPhone's own screen, a sheet on the iPad.
    .onChange(of: !opening && !model.connection.needsSignIn, initial: true) { _, ready in
      if ready { Task { await notifications.screensShown() } }
    }
    .fullScreenCover(isPresented: Binding(get: { notifications.asking && !Self.isPad },
      set: { notifications.asking = $0 })) {
      NotificationsAsk(sheet: false, liveActivity: true).environment(notifications)
    }
    .sheet(isPresented: Binding(get: { notifications.asking && Self.isPad }, set: { notifications.asking = $0 })) {
      NotificationsAsk(sheet: true, liveActivity: false).environment(notifications)
    }
  }
}
