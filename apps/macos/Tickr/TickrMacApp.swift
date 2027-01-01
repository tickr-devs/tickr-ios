#if os(macOS)
import AppKit
#endif
import SwiftUI
import TickrDesign
import TickrKit

#if os(macOS)
/// macOS shell: the main window with a sidebar, the standard Settings window (⌘,) and a
/// menu-bar extra. Appearance follows the system (Defaults.appearance can force one for the tour).
/// Started by `Launcher` (Launcher.swift).
@MainActor
struct TickrMacApp: App {
  /// Narrowest window at which no screen breaks, in points: the sidebar at its widest (the person
  /// can drag it there) beside the widest least screen (`RootView.screenMinWidth`, Trades & days'
  /// table). Derived, not set: a set 1000 cut the trades table at the card's edge.
  static let screensMinWidth: CGFloat = RootView.sidebarMax + RootView.screenMinWidth

  /// Comfortable least width of the main window, in points: the screens' need or the title bar's
  /// (`TitleBarWidth`), whichever is wider, so neither a card nor the title bar's group is cut. On
  /// a display narrower than this the window's least width is the display's (`WindowFit`).
  static func leastWidth(model: AppModel) -> CGFloat {
    max(screensMinWidth, TitleBarWidth.need(model: model))
  }

  /// Comfortable least height of the main window's content (under the title bar), capped to the
  /// display like the width (`WindowFit`), in points: the event strip
  /// above every screen but the Overview and the tallest least screen (`RootView.screenMinHeight`,
  /// the Chart with every study pane), so no card is cut or scrolls inside.
  static let minHeight: CGFloat = EventStrip.height + RootView.screenMinHeight
  /// First size of the main window, in points.
  static let defaultWidth: CGFloat = 1440
  static let defaultHeight: CGFloat = 920

  /// Receives the push token the system gives this Mac (MacAppDelegate.swift).
  @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
  @State private var model: AppModel
  @AppStorage(Defaults.showMenuBarExtra) private var showMenuBarExtra = true

  init() {
    #if DEBUG
    PreviewAPI.serveFixturesIfAsked()
    #endif
    let model = Container.shared.appModel()
    MacOwner.protect(model)
    model.start()
    #if DEBUG
    LayoutSweep.startIfAsked(model: model)
    LayoutSweep.smallestIfAsked(model: model)
    #endif
    _model = State(initialValue: model)
    // Started with `swift run` there is no bundle: still show a Dock icon and the window.
    NSApplication.shared.setActivationPolicy(.regular)
    NSApplication.shared.appearance = Self.appearance(UserDefaults.standard.string(forKey: Defaults.appearance))
  }

  /// The appearance every window takes for a stored choice (Defaults.appearance); nil follows
  /// the system.
  static func appearance(_ choice: String?) -> NSAppearance? {
    switch choice {
    case Defaults.light: NSAppearance(named: .aqua)
    case Defaults.dark: NSAppearance(named: .darkAqua)
    default: nil
    }
  }

  var body: some Scene {
    Window(Text(BrandText.name), id: WindowID.main) {
      MainWindow(model: model, chart: Container.shared.chartModel())
        .withoutScrollIndicators()
    }
    .defaultSize(width: Self.defaultWidth, height: Self.defaultHeight)
    // The design's low title bar (about 40 points) with one line in it.
    .windowToolbarStyle(.unifiedCompact)
    .windowResizability(.contentMinSize)
    .commands {
      // The standard View > Show/Hide Sidebar item (Control-Command-S).
      SidebarCommands()
      AppCommands(model: model)
    }

    Settings {
      SettingsView()
        .withoutScrollIndicators()
        .hintHost()
        // The tour's Settings tips, in the Settings window the tour opens for them.
        .tourHost(.settings)
        .tourRegularScreens()
        .readFailureContext(model)
        // Where the commands go now, for every scene that can show a hold card (ActionCard).
        .environment(\.commandsOnDemo, model.demoDay)
        .environment(model)
        .modifier(SettingsGuest(model: model))
        .tint(Palette.info)
    }

    MenuBarExtra(isInserted: $showMenuBarExtra) {
      MenuBarPanel()
        .withoutScrollIndicators()
        .hintHost()
        .readFailureContext(model)
        // Where the commands go now, for every scene that can show a hold card (ActionCard).
        .environment(\.commandsOnDemo, model.demoDay)
        .environment(model)
        .modifier(GuestOnMac(model: model) { MenuBarPanel.close() })
        .tint(Palette.info)
    } label: {
      // Without an account there is no bot whose state the icon could tell.
      model.guest && !model.demoDay ? Severity.ok.menuBarImage : model.headline.severity.menuBarImage
    }
    .menuBarExtraStyle(.window)
  }
}

/// "Sign in" in the Settings window closes it.
private struct SettingsGuest: ViewModifier {
  @Environment(\.dismissWindow) private var dismissWindow
  let model: AppModel

  func body(content: Content) -> some View {
    content.modifier(GuestOnMac(model: model) { dismissWindow() })
  }
}

/// The standard About panel (app icon, name and version from the bundle) with a one-line
/// description and a link to the source code.
enum AboutPanel {
  /// Where the source code lives.
  static let repository = URL(string: "https://github.com/valentyn-dymaretskyi/Tickr")
  /// Separates the description from the link.
  static let lineBreak = "\n"

  @MainActor
  static func show() {
    let credits = NSMutableAttributedString(string: String(localized: L10n.About.tagline) + lineBreak)
    var link: [NSAttributedString.Key: Any] = [:]
    if let repository { link[.link] = repository }
    credits.append(NSAttributedString(string: String(localized: L10n.About.source), attributes: link))
    let centred = NSMutableParagraphStyle()
    centred.alignment = .center
    let whole = NSRange(location: 0, length: credits.length)
    credits.addAttribute(.paragraphStyle, value: centred, range: whole)
    credits.addAttribute(.font, value: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), range: whole)
    NSApp.activate()
    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
  }
}

enum WindowID {
  /// Id of the main window (SwiftUI scene identity).
  static let main = "main"
}

/// Menu commands: day navigation (⌘[ ⌘] ⌘T) next to the standard ones.
struct AppCommands: Commands {
  let model: AppModel

  /// Key of the Today command (⌘T).
  static let todayKey: KeyEquivalent = "t"

  var body: some Commands {
    CommandGroup(replacing: .appInfo) {
      Button(String(localized: L10n.App.about)) { AboutPanel.show() }
      CheckForUpdatesItem()
    }
    // Help › Show the Tour: the first-run tour again, from its first tip.
    CommandGroup(replacing: .help) {
      Button(String(localized: TourWords.menu)) { Container.shared.tour().replay() }
    }
    CommandMenu(String(localized: L10n.App.dayMenu)) {
      Button(String(localized: L10n.App.previousTradingDay)) { model.showPreviousDay() }
        .keyboardShortcut("[", modifiers: .command)
        .disabled(model.previousDay == nil)
      Button(String(localized: L10n.App.nextTradingDay)) { model.showNextDay() }
        .keyboardShortcut("]", modifiers: .command)
        .disabled(model.isLive || model.dayLocked)
      Button(String(localized: L10n.Common.today)) { model.showToday() }
        .keyboardShortcut(Self.todayKey, modifiers: .command)
        .disabled(model.isLive || model.dayLocked)
    }
  }
}

/// The app menu's "Check for Updates…" (board MacUpdates): brings the main window forward and
/// opens its sheet, which shows the check and its answer.
private struct CheckForUpdatesItem: View {
  @Environment(\.openWindow) private var openWindow
  @State private var updates = Container.shared.appUpdates()

  var body: some View {
    Button(String(localized: L10n.Updates.checkForUpdates)) {
      openWindow(id: WindowID.main)
      NSApp.activate()
      Task { await updates.checkNow() }
    }
    .disabled(updates.check != nil)
  }
}

/// The launch's opening over the first window. Its own view, so the header mark's moves while the
/// window settles re-render only the opening, never the scene, whose rebuild would cut it short.
private struct OpeningOverlay: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    if !model.openingPlayed {
      BrandOpening(
        target: model.overviewMarkCentre,
        targetHeight: model.needsSignIn ? SignInScreen.markHeight(on: .mac) : Tokens.Size.wordmark,
        flying: { model.openingFlying = true },
        finished: { model.openingPlayed = true })
    }
  }
}

/// The screens once this Mac is signed in with the bot, the sign-in until then (mockup v174,
/// board MacSignIn). A development address and the demo day need no sign-in. The launch's opening
/// lands on the sign-in's mark when there is no sign-in, else on the Overview's. A build the bot no
/// longer serves shows "Update required" in place of all of them (board MacUpdates); the bot's
/// minimum is read at launch and whenever the app comes back, before sign-in too.
private struct MacSignInGate: View {
  @Environment(AppModel.self) private var model
  @Environment(\.scenePhase) private var scenePhase
  @State private var state = Container.shared.signInState()
  @State private var gate = Container.shared.appUpdateGate()
  @State private var notifications = Container.shared.notificationPermission()
  @State private var tour = Container.shared.tour()
  @Environment(\.openSettings) private var openSettings

  /// What starts a read of the minimum: another bot, or the app coming to the front.
  private struct SupportCheck: Equatable {
    let endpoint: APIClient.Endpoint
    let active: Bool
  }

  var body: some View {
    Group {
      if gate.blocks {
        UpdateRequiredScreen(endpoint: model.endpoint)
      } else if !model.needsSignIn {
        RootView()
      } else {
        SignInScreen(device: .mac, ended: state.ended, markShown: model.openingPlayed) { centre in
          model.overviewMarkCentre = centre
        }
        .environment(\.withoutAccount, WithoutAccount(demoDay: { model.switchDemoDay(true) }, appSettings: {
          model.settingsTabRequest = .app
          openSettings()
        }))
      }
    }
    // No title in the title bar on the sign-in and update screens either, as on the main screens.
    .toolbar(removing: .title)
    // Where the commands go now: a hold card lets go when the tour or the switch moves them.
    .environment(\.commandsOnDemo, model.demoDay)
    .onChange(of: state.signedIn, initial: true) { _, signedIn in model.use(signedIn: signedIn) }
    .task(id: SupportCheck(endpoint: model.endpoint, active: scenePhase == .active)) {
      if scenePhase == .active { await gate.check(model.endpoint) }
    }
    // A recovery of the account someone started by email shows its cancel sheet (the
    // "Account recovery started" notification brings the app to the front).
    .accountRecovery(model.botEndpoint, active: scenePhase == .active)
    // A link that is down tries at once when the network comes back.
    .onNetworkReturn { await model.networkReturned() }
    // Back at the front: a push registration the bot refused goes again, and the App Store's
    // newest version is read again.
    .onChange(of: scenePhase) { _, phase in
      guard phase == .active else { return }
      Container.shared.pushRegistrar().activated()
      Task { await Container.shared.appUpdates().refresh() }
    }
    // "Turn on notifications" (board PushAsk) comes once the screens show after the opening,
    // never while the app loads or the sign-in shows.
    // The first-run tour (board TourSpec) comes first, once, on a run someone can answer; its
    // last tip is about notifications, so the screen that asks follows the tour's end.
    .onChange(of: model.openingPlayed && !model.needsSignIn, initial: true) { _, ready in
      guard ready, !gate.blocks else { return }
      if !MacAppDelegate.asksForNotifications || !TourAccount.screensShown(model.botEndpoint, tour: tour) {
        askForNotifications()
      }
    }
    // The demo day opens: the tour comes with it for whoever has not seen it, signed in or not.
    .onChange(of: model.demoSwitch) { _, on in
      guard on, model.openingPlayed, !gate.blocks, MacAppDelegate.asksForNotifications else { return }
      tour.screensShown()
    }
    .onChange(of: tour.endings) { _, _ in
      Task { await TourAccount.share(model.botEndpoint, tour: tour) }
      guard !gate.blocks else { return }
      askForNotifications()
    }
    // The tour runs on the demo day the app carries (board PTourBar), held on its example moment:
    // nothing it shows or asks reaches the bot, and the bot's own data comes back when it ends,
    // however it ends.
    .onChange(of: tour.running, initial: true) { _, running in
      Container.shared.demoSource().tour(running)
      model.setTouring(running)
    }
    // The bot's own status is still read while the tour shows the demo day: its alarm ends it.
    .task(id: tour.running) {
      guard tour.running else { return }
      await TourWatch.watch(model.botEndpoint, tour: tour)
    }
    // Update required takes the screen from the tour at once.
    .onChange(of: gate.blocks, initial: true) { _, blocks in
      tour.hold(.update, blocks)
    }
    .sheet(isPresented: $notifications.asking) {
      NotificationsAsk(sheet: true, liveActivity: false).environment(notifications)
    }
  }

  /// Without an account no bot has anything to tell this Mac: the question comes after the sign-in.
  private func askForNotifications() {
    guard !model.guest else { return }
    Task { await notifications.screensShown() }
  }
}

/// The main window's content at its least size or larger.
///
/// The least size comes from data and constants only (`TickrMacApp.leastWidth`, `minHeight`),
/// capped to the room the window's screen leaves it (`WindowFit`), and
/// never from the screens' layout, so a screen that changes its layout while the window is
/// resized (a card arrangement picked by width, a chart's panes) can never move the window's
/// minimum and start AppKit's "Update Constraints in Window" loop. Screens fit themselves into
/// the window instead. The width follows the title bar's day controls, so it changes only when
/// the shown day's text does, never during a resize.
private struct MainWindow: View {
  let model: AppModel
  let chart: ChartModel
  /// The room the window's screen leaves its content (`ScreenRoomReader`); nil until the window
  /// is on a screen.
  @State private var room: CGSize?
  /// "Check for Updates…" (`CheckForUpdatesItem`) shows its sheet over this window.
  @State private var updates = Container.shared.appUpdates()

  var body: some View {
    let comfortable = CGSize(width: TickrMacApp.leastWidth(model: model), height: TickrMacApp.minHeight)
    WindowFrame(minSize: WindowFit.least(comfortable: comfortable, room: room)) {
      MacSignInGate()
        .background(ScreenRoomReader { if room != $0 { room = $0 } })
        .overlay { OpeningOverlay() }
        // The first-run tour's tips over the window, in the Mac's words.
        .tourHost(.screens)
        .tourRegularScreens()
        .environment(\.tourSaysDataBack, !model.guest && !model.demoSwitch)
        .modifier(GuestOnMac(model: model))
        .readFailureContext(model)
        .environment(model)
        .environment(chart)
        // The design's accent for links, selection and controls (as on iOS), not the system blue.
        .tint(Palette.info)
        .sheet(isPresented: Binding(get: { updates.check != nil }, set: { if !$0 { updates.check = nil } })) {
          UpdateCheckSheet().tint(Palette.info)
        }
    }
  }
}

#endif

/// The main window's content at the window's size, never smaller than `minSize`.
///
/// It answers every size question from those numbers alone and never asks its content. The
/// window's hosting view asks for its least size on every layout pass (each display frame of a
/// scroll or an animation): through a `.frame(minWidth:maxWidth:minHeight:maxHeight:)` that
/// question laid out the whole screen a second time at another size, its scroll view and every
/// text included (Instruments on the installed app, 2026-11-16: 8% of the main thread while
/// scrolling the Overview).
struct WindowFrame: Layout {
  let minSize: CGSize

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    CGSize(
      width: max(proposal.width ?? minSize.width, minSize.width),
      height: max(proposal.height ?? minSize.height, minSize.height))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for subview in subviews {
      subview.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(bounds.size))
    }
  }
}
