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
  /// The front and background changes so far, so the live socket takes them in order.
  @State private var sceneSteps = 0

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
        .background { TypesettingLanguage() }
        // Long-press hints (`hint`) draw their bubble over the whole window.
        .hintHost()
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
        // Once the opening has finished and nobody touches the screen for a moment, Settings is
        // built out of sight, so the gear and the tour's Settings tips open it without the first
        // build's wait. Touches are watched from launch, so a drag begun during the opening counts.
        .task { await SettingsPrewarm.run(model: model) { !opening } }
        // A link that is down tries at once when the network comes back.
        .onNetworkReturn { await model.networkReturned() }
        .readFailureContext(model)
        .environment(model)
        .tint(Palette.info)
        // A Live Activity button: tickrbot://positions, chart or activity opens that tab.
        .onOpenURL { url in
          if let link = AppLink(url: url) { model.selectedTab = AppTab(link) }
        }
        // Live Activities may be turned on in Settings while the app is away.
        .onChange(of: scenePhase) { _, phase in
          // In the background iOS may suspend the app and cut the reads on their way; they are
          // sent again once it is active (`AppForeground`).
          // The live socket closes with the app and opens again when it is back in front.
          let socket = Container.shared.liveSocket()
          if phase == .background || phase == .active {
            sceneSteps += 1
            let step = sceneSteps
            Task { await socket.scene(active: phase == .active, step: step) }
          }
          if phase == .background { Container.shared.appForeground().wentToBackground() }
          guard phase == .active else { return }
          Container.shared.appForeground().cameToFront()
          LiveActivityTokens.current(Container.shared.pushRegistrar(), front: true)
          Container.shared.pushRegistrar().activated()
          Task { await Container.shared.appUpdates().refresh() }
        }
    }
  }
}

/// The app's screens once the phone is signed in with the bot, the sign-in until then (mockup
/// v174, boards IOSSignIn and IPadSignIn: the iPad takes the Mac's sign-in at touch sizes). The
/// demo day and a development address need no sign-in. The launch's opening lands on the
/// sign-in's wordmark when there is no sign-in, else on Home's. A build the bot no longer serves
/// shows "Update required" in place of all of them (board IOSUpdates); the bot's minimum is read
/// at launch and whenever the app comes back, before sign-in too.
private struct PhoneSignInGate: View {
  @Environment(AppModel.self) private var model
  @Environment(\.scenePhase) private var scenePhase
  @State private var state = Container.shared.signInState()
  @State private var gate = Container.shared.appUpdateGate()
  @State private var notifications = Container.shared.notificationPermission()
  @State private var tour = Container.shared.tour()
  /// Settings is open over the sign-in, for what belongs to the app.
  @State private var appSettings = false
  let opening: Bool

  /// The bot whose minimum build is read: the configured address, signed in or not.
  private var endpoint: APIClient.Endpoint? {
    model.connection.url.map { model.connection.endpoint(for: $0) }
  }

  /// The bot's own endpoint, also while the tour shows the demo day.
  private var botEndpoint: APIClient.Endpoint? {
    let bot = model.connection.touring(false)
    return bot.url.map { bot.endpoint(for: $0) }
  }

  /// What starts a read of the minimum: another bot, or the app coming to the front.
  private struct SupportCheck: Equatable {
    let endpoint: APIClient.Endpoint?
    let active: Bool
  }

  /// Whether this is an iPad, where the screen is a sheet over the Mac's screens.
  private static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

  var body: some View {
    Group {
      if gate.blocks {
        UpdateRequiredScreen(endpoint: endpoint)
      } else if model.connection.needsSignIn {
        signIn
      } else {
        AdaptiveRoot()
          .onAppear { appSettings = false }
      }
    }
    .environment(\.guestSignIn, model.connection.guest ? GuestSignIn { showSignIn() } : nil)
    .environment(\.tourSaysDataBack, !model.connection.guest && !model.connection.demo)
    // A recovery of the account someone started by email shows its cancel sheet (the
    // "Account recovery started" notification brings the app to the front).
    .accountRecovery(botEndpoint, active: scenePhase == .active)
    // Where the commands go now: a hold card lets go when the tour or the switch moves them.
    .environment(\.commandsOnDemo, model.connection.showsDemo)
    .onChange(of: state.signedIn) { _, signedIn in model.connection = model.connection.signedIn(signedIn) }
    .task(id: SupportCheck(endpoint: endpoint, active: scenePhase == .active)) {
      guard scenePhase == .active, let endpoint else { return }
      // The bot's live card, started here when the phone has none (swiped away, reinstalled):
      // first, since iOS starts one only while the app is in front.
      if !gate.blocks, !model.connection.needsSignIn { LiveActivityTokens.restore(endpoint) }
      await gate.check(endpoint)
    }
    // "Turn on notifications" (board PushAsk) comes once the screens show after the opening,
    // never while the app loads or the sign-in shows: the iPhone's own screen, a sheet on the iPad.
    // The first-run tour (board TourSpec) comes first, once; its last tip is about
    // notifications, so the screen that asks follows the tour's end.
    .onChange(of: !opening && !model.connection.needsSignIn, initial: true) { _, ready in
      guard ready, !gate.blocks else { return }
      if !TourAccount.screensShown(botEndpoint, tour: tour) { askForNotifications() }
    }
    // The demo day opens: the tour comes with it for whoever has not seen it, signed in or not.
    .onChange(of: model.connection.demo) { _, on in
      guard on, !opening, !gate.blocks, tour.screensShown() else { return }
      // The switch is in Settings: the tour starts over the screens, not under it.
      model.settingsShown = false
    }
    .onChange(of: tour.endings) { _, _ in
      Task { await TourAccount.share(botEndpoint, tour: tour) }
      guard !gate.blocks else { return }
      askForNotifications()
    }
    // The tour runs on the demo day the app carries (board PTourBar), held on its example moment:
    // nothing it shows or asks reaches the bot, and the bot's own data comes back when it ends,
    // however it ends.
    .onChange(of: tour.running, initial: true) { _, running in
      Container.shared.demoSource().tour(running)
      model.connection = model.connection.touring(running)
    }
    // The bot's own status is still read while the tour shows the demo day: its alarm ends it.
    .task(id: tour.running) {
      guard tour.running else { return }
      await TourWatch.watch(botEndpoint, tour: tour)
    }
    // Update required takes the screen from the tour at once.
    .onChange(of: gate.blocks, initial: true) { _, blocks in
      tour.hold(.update, blocks)
    }
    .fullScreenCover(isPresented: Binding(get: { notifications.asking && !Self.isPad },
      set: { notifications.asking = $0 })) {
      NotificationsAsk(sheet: false, liveActivity: true).environment(notifications)
    }
    .sheet(isPresented: Binding(get: { notifications.asking && Self.isPad }, set: { notifications.asking = $0 })) {
      NotificationsAsk(sheet: true, liveActivity: false).environment(notifications)
    }
  }

  /// The sign-in, with the demo day and the app's settings under it: Settings is pushed on the
  /// iPhone and a sheet on the iPad, as over the screens.
  private var signIn: some View {
    let device = SignInDevice.current
    return NavigationStack {
      SignInScreen(device: device, ended: state.ended, markShown: !opening) { centre in
        model.homeMarkCentre = centre
        model.homeMarkHeight = SignInScreen.markHeight(on: device)
      }
      .toolbarVisibility(.hidden, for: .navigationBar)
      .navigationDestination(isPresented: settings(on: .iPhone)) {
        SettingsView(back: GuestWords.signIn).pushedScreen()
      }
    }
    .guestSettings(shown: settings(on: .iPad), demoDay: demoDay)
    .environment(\.withoutAccount, WithoutAccount(demoDay: { demoDay.wrappedValue = true },
      appSettings: { appSettings = true }))
  }

  private var demoDay: Binding<Bool> {
    Binding(get: { model.connection.demo }, set: { model.connection = model.connection.demo($0) })
  }

  /// `appSettings` for the way `device` shows it; always closed on another.
  private func settings(on device: SignInDevice) -> Binding<Bool> {
    Binding(get: { appSettings && SignInDevice.current == device }, set: { appSettings = $0 })
  }

  /// "Sign in", from the demo day or from Settings: the demo day goes off and the sign-in shows.
  private func showSignIn() {
    appSettings = false
    model.settingsShown = false
    model.connection = model.connection.demo(false)
  }

  /// Without an account no bot has anything to tell this device: the question comes after the
  /// sign-in.
  private func askForNotifications() {
    guard !model.connection.guest else { return }
    Task { await notifications.screensShown() }
  }
}
