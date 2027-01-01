#if os(macOS)
import AppKit
#else
import UIKit
#endif
import SwiftUI
import TickrDesign
import TickrKit

#if os(macOS)
/// The Settings window (⌘,): `SettingsPages` at one size, drawn up into the window's title bar.
struct SettingsView: View {
  @Environment(AppModel.self) private var model
  @State private var tab: SettingsTab
  @Environment(\.guestSignIn) private var guestSignIn
  @State private var tour = Container.shared.tour()
  /// Height of the title bar the window still reserves above the content (measured): the list and
  /// the page's name are drawn into it, so the content asks for that much less height.
  @State private var titleInset: CGFloat = 0
  @Environment(\.dismissWindow) private var dismissWindow

  /// Size of the Settings window, in points: one size for every page, so choosing another never
  /// resizes the window; a longer page scrolls inside it.
  static let width: CGFloat = 900
  static let height: CGFloat = 640

  /// The window opens on the bot's status; previews and the layout checks open another page.
  init(tab: SettingsTab = .status) {
    _tab = State(initialValue: tab)
  }

  var body: some View {
    SettingsPages(tab: $tab, demoDay: Binding(get: { model.demoSwitch }, set: { model.switchDemoDay($0) }),
      tourLeft: { dismissWindow() })
    .frame(width: Self.width, height: Self.height)
    .background(Palette.background)
    // The window still adds the title bar's height below a view drawn up into it; the view asks
    // for that much less, so the window ends where the page does, with no empty band.
    .padding(.bottom, -titleInset)
    // No title bar of its own: the window buttons stand over the list, and the page's name is in
    // the page. The window keeps that name for the Window menu.
    .ignoresSafeArea(.container, edges: .top)
    .navigationTitle(Text(tab.shown(guest: guestSignIn != nil && !tour.running).title))
    // The tour starts on the main window (from Help here, or as the demo day first opens): this one
    // makes way, and the tour's Settings tips open it again.
    .onChange(of: tour.running) { _, running in
      if running, tour.screen != .settings { dismissWindow() }
    }
    .toolbar(removing: .title)
    .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
    // Read once: the title bar's height does not change, and following it while the window
    // resizes would feed the window's own resizing back into its size (a layout loop).
    .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { inset in
      if titleInset == 0 { titleInset = inset }
    }
  }
}
#else
/// Settings on an iPad and on the unfolded iPhone Duo in landscape (boards PAccIPad, PAccDuo): the
/// Mac's `SettingsPages` as a sheet over the screens, closed by its ✕. It takes the design's size
/// where the window has the room and the window's own where it has not.
struct SettingsSheet: View {
  @State private var tab = SettingsTab.status
  @Environment(\.dismiss) private var dismiss
  /// The iPad's "Demo day" switch (`RegularScreens.demoDay`).
  let demoDay: Binding<Bool>

  /// Size of the sheet, in points, on every page: a longer page scrolls inside it.
  static let width: CGFloat = 900
  static let height: CGFloat = 680

  var body: some View {
    SettingsPages(tab: $tab, demoDay: demoDay, close: { dismiss() }, tourLeft: { dismiss() })
      .frame(minWidth: 0, idealWidth: Self.width, maxWidth: .infinity,
        minHeight: 0, idealHeight: Self.height, maxHeight: .infinity)
      .background(Palette.background)
      .presentationSizing(.fitted)
      .presentationGround()
      .hintHost()
      // The tour's Settings tips stand over the sheet, which covers the screens' own host.
      .tourHost(.settings)
      .tourRegularScreens()
  }
}
#endif

/// Settings as the design draws it on the Mac, the iPad and the unfolded Duo: the list of pages at
/// the leading edge (the account, the bot's pages, this app's), and beside it the chosen page's name
/// over its cards. The app's own preferences are editable; the bot's configuration is shown
/// read-only because it lives in config/bot.toml, not in the app.
struct SettingsPages: View {
  @Environment(AppModel.self) private var model
  @Binding var tab: SettingsTab
  /// The "Demo day" switch, which each app keeps in its own place.
  let demoDay: Binding<Bool>
  /// Closes Settings; nil where the window has its own close button.
  var close: (() -> Void)?
  /// The first-run tour left its Settings tips: what it opened for them goes.
  let tourLeft: () -> Void
  /// Where the page is scrolled; back to the top on each page, never the last one's offset.
  @State private var scroll = ScrollPosition(edge: .top)
  /// The first-run tour: its Settings tips show their page here.
  @State private var tour = Container.shared.tour()
  @Environment(\.guestSignIn) private var guestSignIn

  /// Nobody is signed in: only the account's page and this app's. The tour's Settings tips stand on
  /// the bot's pages, so while it runs they all show, on the demo day.
  private var guest: Bool { guestSignIn != nil && !tour.running }
  /// The page shown.
  private var page: SettingsTab { tab.shown(guest: guest) }
  /// What the pages read, if anything.
  private var read: APIClient.Endpoint? { Self.read(model.endpoint, signedOut: guestSignIn != nil) }

  /// What the pages read at `endpoint`: while nobody is signed in only the demo day. Over the sign-in
  /// the iPad's model may still hold the address of the session that ended.
  static func read(_ endpoint: APIClient.Endpoint, signedOut: Bool) -> APIClient.Endpoint? {
    signedOut && !DemoDay.isDemo(endpoint.baseURL) ? nil : endpoint
  }

  /// Least height of the row with the page's name, in points.
  static let headerHeight: CGFloat = 52
  /// The page's name: 17-point bold on the Mac.
  static let nameFont = Font.system(.title2, weight: .bold)
  /// SF Symbol of the close button.
  static let closeSymbol = "xmark"
  /// Accessibility id of the close button, for the UI tests.
  static let closeID = "settings-close"

  var body: some View {
    HStack(spacing: 0) {
      SettingsList(selection: Binding(get: { page }, set: { tab = $0 }), guest: guest)
      VStack(alignment: .leading, spacing: 0) {
        header
        ScrollView {
          ScrollViewReader { reader in
            pane
              .padding([.horizontal, .bottom], Tokens.Space.l)
              .padding(.top, Tokens.Space.xxs)
              .tourScroll(reader, on: .settings)
          }
        }
        .scrollPosition($scroll)
        .scrollEdgeHints()
        .scrollBounceBehavior(.basedOnSize)
        .onChange(of: page) { _, _ in scroll.scrollTo(edge: .top) }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    // A stop with positions open asks over the window it was pressed in.
    .botCommandQuestions(in: .settings)
    // A press elsewhere asked for a page (the sidebar's foot, the headline): show it.
    .onChange(of: model.settingsTabRequest, initial: true) { _, request in
      guard let request else { return }
      tab = request
      model.settingsTabRequest = nil
    }
    .task(id: read) { if read != nil { await model.followJobs() } }
    // The account's, the broker's and the trading mode's pages show these. One reader for all of
    // them: a page that goes never ends the reads of the one that came.
    .task(id: read) { if read != nil { await model.followBrokerAccounts() } }
    .task(id: read) { if read != nil { await model.followBroker() } }
    .onChange(of: tour.step, initial: true) { old, step in
      switch step {
      case .settings: tab = .environment
      case .alerts: tab = .notifications
      default:
        if old?.screen == .settings { tourLeft() }
      }
    }
  }

  /// The page's name, after a way back on a page opened from another.
  private var header: some View {
    HStack(spacing: Tokens.Space.s) {
      if let parent = page.parent {
        Button { tab = parent } label: {
          Label { Text(parent.title) } icon: { Image(systemName: Symbols.previous) }
        }
        .buttonStyle(.icon(compact: true))
        .keyboardShortcut(.cancelAction)
      }
      Text(page.title)
        .font(Self.nameFont)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      if let close {
        Spacer(minLength: Tokens.Space.s)
        Button(action: close) {
          Label { Text(ListWords.close) } icon: { Image(systemName: Self.closeSymbol) }
        }
        .buttonStyle(.icon())
        .keyboardShortcut(page.parent == nil ? .cancelAction : nil)
        .accessibilityIdentifier(Self.closeID)
      }
    }
    .padding(.leading, Tokens.Space.l)
    .padding(.trailing, close == nil ? Tokens.Space.l : Tokens.Space.m)
    .padding(.vertical, Tokens.Space.xs)
    .frame(minHeight: Self.headerHeight)
  }

  @ViewBuilder private var pane: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      // The page's cards rise one after another each time a page is shown, as the design's.
      Group(subviews: paneCards) { cards in
        ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
          card.rise(step: index)
        }
      }
    }
    // A new identity per page: the next page's cards rise afresh.
    .id(page)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var paneCards: some View {
    switch page {
    case .account: AccountSettings(openBroker: { tab = .broker }, openDevices: { tab = .devices })
    case .broker: BrokerSettings()
    case .devices: DevicesList(client: model.devicesClient, wide: true)
    case .status: StatusSettings()
    case .trading: TradingSettings()
    case .environment: EnvironmentSettings()
    case .notifications: NotificationSettings()
    case .storage: StorageSettings()
    case .advanced: AdvancedSettings()
    case .app: AppSettings(demoDay: demoDay)
    }
  }
}

// MARK: - Status and control

/// The bot now and what can be told to it: its connection, its state with Start, Stop and Pause,
/// today's session, the morning check and the system.
struct StatusSettings: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SettingsCard(L10n.SignIn.connection) { linkLine }
    BotServiceCard()
    SessionSection()
    MorningCheckSection()
    SystemSection()
  }

  /// The bot's address; the demo day by its name (on the iPad it stands in the address's place).
  private var address: Text {
    DemoDay.isDemo(model.address) ? Text(L10n.Settings.demoDay)
      : Text(verbatim: model.address.host() ?? model.address.absoluteString)
  }

  /// The link's words and tone: the app at it by itself is not a lost bot, and an answer that carries
  /// no current status (`silent`) is not a bot in order.
  static func words(_ link: LinkAnswer, silent: Bool = false) -> (text: LocalizedStringResource, tone: Tone) {
    switch link {
    case .connected where silent: (L10n.Settings.linkNotCurrent, .warning)
    case .connected: (L10n.Settings.linkConnected, .profit)
    case .connecting: (LinkAnswer.connectingWords, .neutral)
    case .reconnecting: (LinkAnswer.reconnectingWords, .warning)
    case .unreachable: (L10n.Settings.notReachable, .loss)
    }
  }

  /// "api.tickr.bot · ● Connected": the address in mono, the state in the body font. One pulse
  /// when the state of the link changes, never per read.
  private var linkLine: some View {
    let link = LinkAnswer.of(answered: model.response != nil, failed: model.fetchError != nil,
      message: model.connectionMessage)
    // Off by its schedule the bot is expected to be silent.
    let silent = model.botRun?.calm != true && (model.status == nil || model.response?.silent == true)
    let (words, tone) = Self.words(link, silent: silent)
    return HStack(spacing: Tokens.Space.s) {
      address
        .font(Tokens.Typography.calloutMono)
        .foregroundStyle(Palette.textSecondary)
        .textSelection(.enabled)
      Spacer(minLength: Tokens.Space.s)
      HStack(spacing: Tokens.Space.xs) {
        PulseDot(tone.fill, event: words.key)
        if let error = model.fetchError {
          ReadFailureNote(words, detail: error, tone: tone, defersToConnection: false)
        } else {
          Text(words)
        }
      }
      .foregroundStyle(tone.text)
    }
    .font(Tokens.Typography.callout)
    .fixedSize(horizontal: false, vertical: true)
  }
}

// MARK: - This app

/// What belongs to this app alone: on the Mac the menu bar, everywhere the appearance, the demo day,
/// the way back to the first-run tour and the version.
private struct AppSettings: View {
  let demoDay: Binding<Bool>
  #if os(macOS)
  @AppStorage(Defaults.showMenuBarExtra) private var showMenuBarExtra = true
  @Environment(\.openWindow) private var openWindow
  #else
  @Environment(\.dismiss) private var dismiss
  #endif
  @State private var tour = Container.shared.tour()

  var body: some View {
    #if os(macOS)
    HStack(alignment: .top, spacing: Tokens.Space.s) {
      SettingsCard(L10n.Settings.menuBar) {
        SwitchRow(L10n.Settings.showInMenuBar, isOn: $showMenuBarExtra)
      }
      ThemeCard()
    }
    .fixedSize(horizontal: false, vertical: true)
    #else
    ThemeCard()
    #endif
    DemoDaySection(isOn: demoDay)
    SettingsCard(TourWords.help) {
      Button {
        showTour()
      } label: {
        HStack(spacing: Tokens.Space.s) {
          Text(tour.seen ? TourWords.replay : TourWords.take)
            .font(Tokens.Typography.body)
            .foregroundStyle(Palette.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
          Chevron().foregroundStyle(Palette.textQuaternary)
        }
        .touchTarget()
      }
      .buttonStyle(.plain)
    }
    // This build, and "Update available ›" when the App Store has a newer one (board MacUpdates).
    SettingsCard(L10n.Settings.about) {
      SettingsRow(L10n.Updates.version) { AppVersionValue() }
    }
  }

  /// The tour from its first tip, over the screens rather than under Settings.
  private func showTour() {
    #if os(macOS)
    openWindow(id: WindowID.main)
    NSApplication.shared.activate()
    #else
    dismiss()
    #endif
    tour.replay()
  }
}

/// The Notifications page's "Notifications · Off" (board PushAsk): Turn on opens the screen that
/// asks, or the system's settings once the system was told no.
private struct NotificationsOffRow: View {
  let permission: NotificationPermission

  var body: some View {
    HStack(spacing: Tokens.Space.s) {
      Image(systemName: NotificationsAskLayout.bellSymbol)
        .foregroundStyle(Palette.warningText)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        Text(L10n.Notifications.row)
          .font(Tokens.Typography.body)
          .foregroundStyle(Palette.textPrimary)
        Text(L10n.Notifications.rowLine)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textQuaternary)
      }
      .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: Tokens.Space.s)
      StatusPill(L10n.Notifications.off, tone: .warning)
      Button(String(localized: L10n.Notifications.turnOn)) { permission.turnOn() }
        .buttonStyle(.action(.secondary, size: .compact))
    }
  }
}

/// The design's "Appearance": System, Light or Dark as the apps' `SegmentSwitch`. A choice other
/// than System holds every window of the app in that appearance (Defaults.appearance).
private struct ThemeCard: View {
  @AppStorage(Defaults.appearance) private var appearance = ""

  /// The choices, by their stored value; the empty value follows the system.
  static let choices = ["", Defaults.light, Defaults.dark]

  var body: some View {
    SettingsCard(L10n.Settings.appearance) {
      SegmentSwitch(options: Self.choices.map { ($0, Text(Self.title($0))) },
        selection: Binding(get: { appearance }, set: { choose($0) }))
        .accessibilityLabel(Text(L10n.Settings.theme))
    }
  }

  private static func title(_ value: String) -> LocalizedStringResource {
    switch value {
    case Defaults.light: L10n.Settings.themeLight
    case Defaults.dark: L10n.Settings.themeDark
    default: L10n.Settings.themeSystem
    }
  }

  /// Switches at once, as the system's own appearance setting does: a fade over the switch only
  /// delays the new colours.
  private func choose(_ value: String) {
    appearance = value
    #if os(macOS)
    NSApplication.shared.appearance = TickrMacApp.appearance(value)
    #else
    DeviceAppearance.apply()
    #endif
  }
}

/// The "Demo day" switch as a card: the name with a one-line explanation, the demo chip while it
/// is on, and the switch in the Sandbox badge's colour. On, the app shows the demo day in place of
/// the bot and remembers the choice; the address and the sign-in are untouched.
private struct DemoDaySection: View {
  @Binding var isOn: Bool

  /// Accessibility id of the switch, for the UI tests.
  static let id = "settings-demo-day"

  var body: some View {
    SettingsCard(L10n.Settings.demoDay, footnote: Text(L10n.Settings.demoDayExplanation)) {
      HStack(spacing: Tokens.Space.m) {
        Toggle(isOn: $isOn) {
          Text(L10n.Settings.demoDay)
        }
        .labelsHidden()
        .toggleStyle(.designSwitch(tint: Palette.warning))
        .accessibilityIdentifier(Self.id)
        Text(L10n.Settings.demoDay)
          .font(Tokens.Typography.body)
          .foregroundStyle(Palette.textSecondary)
          .accessibilityHidden(true)
        Spacer(minLength: Tokens.Space.s)
      }
    } trailing: {
      // On: the demo day's own environment badge (dashed violet), the one look of the demo.
      if isOn {
        EnvironmentBadge.demoDay
      }
    }
    .animation(Tokens.Motion.quick, value: isOn)
  }
}

// MARK: - Trading

/// The bot's trading rules, changed here, with their history (mockup PRules, variant A); a bot that
/// does not serve its settings (an older one, the demo day) shows the values it names, read-only.
private struct TradingSettings: View {
  @Environment(AppModel.self) private var model
  @State private var showsHistory = false

  var body: some View {
    let store = model.tradingRules
    // A real container, not a group: the read below then runs once, whichever page it holds.
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      if !store.served {
        TradingValues()
      } else if showsHistory {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          Button { showsHistory = false } label: { BackCapsule(TradingRulesText.title) }
            .buttonStyle(.backCapsule)
          Text(TradingRulesText.history)
            .font(Tokens.Typography.heading)
            .foregroundStyle(Palette.textPrimary)
            .accessibilityAddTraits(.isHeader)
          TradingRulesHistoryView(store, reachable: reachable, owner: model.rulesOwner.look, actions: model.tradingRulesActions)
        }
      } else {
        TradingRulesView(store, hours: model.jobs?.session, account: model.account?.account,
          reachable: reachable, owner: model.rulesOwner.look, actions: model.tradingRulesActions) {
          showsHistory = true
        }
      }
    }
    // Read again when the link comes back: the rules may have changed meanwhile.
    .task(id: reachable ? model.endpoint : nil) { await model.refreshTradingRules() }
  }

  private var reachable: Bool { model.fetchError == nil }
}

/// The values the bot names, to read only.
private struct TradingValues: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    if let settings = model.settings {
      // One column: three cards across are too cramped at the window's width.
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        SettingsCard(L10n.Common.strategy) {
          SettingsRow(L10n.Settings.activeStrategy) {
            Text(verbatim: settings.activeStrategy).foregroundStyle(Palette.accentText)
          }
        }
        SettingsCard(L10n.Common.risk) {
          SettingsRow(L10n.Settings.plannedLoss, value: Money.usd(settings.risk.plannedLossUsd.value))
          SettingsRow(L10n.Settings.notionalCap, value: Money.usd(settings.risk.positionNotionalCapUsd.value))
          SettingsRow(L10n.Settings.dailyLossLimit, value: Money.usd(settings.risk.maxDailyLossUsd.value))
          SettingsRow(L10n.Settings.maxOpenPositions, value: "\(settings.risk.maxOpenPositions)")
          SettingsRow(L10n.Settings.maxQuoteAge, value: Format.seconds(settings.risk.maxQuoteAgeSeconds.value))
        }
        SettingsCard(L10n.Settings.session) {
          // Today's own times: the last session the bot trades in may end after the regular close.
          if let session = model.jobs?.session {
            SettingsRow(L10n.Settings.lastEntry, value: Self.time(session.lastEntryAt))
            SettingsRow(L10n.Settings.flatten, value: Self.time(session.flattenAt))
          }
          SettingsRow(L10n.Settings.halfDays) {
            Text(settings.session.halfDaysEnabled ? L10n.Settings.traded : L10n.Settings.notTraded)
          }
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      Text(L10n.Settings.configFootnote)
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textQuaternary)
        .padding(.horizontal, Tokens.Space.l)  // level with the text inside the cards
    } else {
      SettingsCard(L10n.Common.strategy) {
        Group {
          if let error = model.settingsError {
            ReadFailureNote(L10n.ReadFailed.settings, detail: error, standsAlone: true)
          } else {
            Text(L10n.Settings.readingSettings)
          }
        }
        .font(Tokens.Typography.body)
        .foregroundStyle(Palette.textTertiary)
      }
    }
  }

  private static func time(_ time: WireTime) -> String { String(localized: L10n.Risk.clock(Format.marketMinute(time.date))) }
}

// MARK: - Notifications

/// Which alerts go where (GET /alerts, PUT /alerts/routing; mockup p-notif, MacNotif): the shared
/// `NotificationSettingsView` in its narrow layout, which fits the window's one width. Each chip
/// is one change sent to the bot at once.
private struct NotificationSettings: View {
  @Environment(AppModel.self) private var model
  @State private var signIn = Container.shared.signInState()
  @State private var permission = Container.shared.notificationPermission()

  var body: some View {
    let routing = model.alertRouting
    // Off on this device: said first, since no choice below reaches it until they are on.
    // At a development address nobody signed in, so nobody is asked.
    if model.accountSignedIn(signIn), permission.isOff {
      SettingsCard(L10n.Settings.thisApp) { NotificationsOffRow(permission: permission) }
    }
    Group {
      if let alerts = routing.alerts {
        NotificationSettingsView(alerts, routing: routing, wide: false) { cell, on in
          Task { await model.setAlertRoute(cell, on: on) }
        } changeAll: { cells, on in
          Task { await model.setAlertRoutes(cells, on: on) }
        }
      } else if let error = routing.readError {
        SettingsCard(AlertText.title) { ReadFailureNote(AlertText.readFailed, detail: error, standsAlone: true) }
      } else {
        SettingsCard(AlertText.title) { NotificationSettingsLoading() }
      }
    }
    .tourTarget(.alerts)
    .task(id: model.endpoint) { await model.refreshAlerts() }
    .task { await permission.refresh() }
  }
}

// MARK: - Broker

/// The broker's accounts, which of them the bot trades, and the keys it uses.
private struct BrokerSettings: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    BrokerAccountSection()
    Group {
      if let document = model.broker.document {
        SettingsCard(BrokerKeyText.title) {
          BrokerKeyPanel(BrokerKeyCard(document, running: model.status?.environment))
        }
      } else if let error = model.broker.error {
        SettingsCard(BrokerKeyText.title) { ReadFailureNote(BrokerKeyText.readFailed, detail: error, standsAlone: true) }
      }
    }
  }
}

// MARK: - Environment

/// The Environment pane: the trading mode with the bot's checks before live trading
/// and live trading's switch (`TradingModePanel`), then the trading gate with its cause and whether
/// new entries are allowed.
private struct EnvironmentSettings: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Group {
      let raw = model.status?.environment ?? model.settings?.environment
      let live = model.liveControl
      // The page's name already says "Trading mode".
      SettingsCard(L10n.Settings.environment, info: L10n.Settings.environmentFixed) {
        TradingModePanel(raw.flatMap(BotEnvironment.init(rawValue:)), card: model.readiness.map(ReadinessCard.init),
          error: model.readinessError, live: live)
      } trailing: {
        if let raw { TradingModeBadge(raw, card: live?.card) }
      }
      // The tour's Settings tip lights the trading mode.
      .tourTarget(.settings)
      // On this card alone: a task on the group would run once for each of its cards.
      .task(id: model.endpoint) { await model.followReadiness() }
      if let status = model.status {
        let gate = status.tradingGate
        let entries = NewEntries.of(status, stands: model.standingStatus != nil)
        SettingsCard(L10n.Settings.rightNow) {
          WrappingRow(L10n.Settings.tradingGate,
            value: String(localized: gate.open ? L10n.Settings.gateOpen : L10n.Settings.gateClosed)
              + Format.itemSeparator + ApiText.gate(gate),
            color: gate.open ? Palette.profitText : Palette.lossText)
          WrappingRow(L10n.Settings.newEntries, value: String(localized: entries.title), color: entries.color)
        }
      }
    }
  }
}

/// Whether the bot may open new positions: off while the gate is closed, paused by the
/// operator's entry-stop, blocked by the bot after refused stops, else allowed; off too under a
/// stopped bot, unknown under a silent one.
enum NewEntries: Equatable {
  case allowed, paused, blocked, off, unknown

  var title: LocalizedStringResource {
    switch self {
    case .allowed: L10n.Settings.entriesAllowed
    case .paused: L10n.Settings.entriesPaused
    case .blocked: L10n.Settings.entriesBlocked
    case .off: L10n.Settings.entriesOff
    case .unknown: L10n.Risk.entriesUnknown
    }
  }

  var color: Color {
    switch self {
    case .allowed: Palette.profitText
    case .paused, .blocked: Palette.warningText
    case .off: Palette.lossText
    case .unknown: Palette.textQuaternary
    }
  }

  /// The state of `status`; `stands`: the bot wrote it lately, so what it allows still holds.
  static func of(_ status: StatusV1, stands: Bool) -> NewEntries {
    guard status.tradingGate.open, status.botState != .stopped else { return .off }
    return switch status.entriesHold {
    case .paused: .paused
    case .stopsRefused: .blocked
    case nil: stands ? .allowed : .unknown
    }
  }
}

/// A key–value row whose value may run long (a gate's cause): the value wraps at the trailing
/// edge rather than pushing past the card.
private struct WrappingRow: View {
  let label: LocalizedStringResource
  let value: String
  let color: Color

  init(_ label: LocalizedStringResource, value: String, color: Color) {
    self.label = label
    self.value = value
    self.color = color
  }

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
      Text(label)
        .font(Tokens.Typography.body)
        .foregroundStyle(Palette.textSecondary)
        .fixedSize()
      Spacer(minLength: Tokens.Space.m)
      Text(verbatim: value)
        .font(Tokens.Typography.bodyMono)
        .foregroundStyle(color)
        .multilineTextAlignment(.trailing)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }
}

// MARK: - Storage

private struct StorageSettings: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    // Plain words on a failed read: its technical cause is the connection banner's (Details) or
    // the Trades screen's.
    SettingsCard(L10n.Settings.history, footnote: model.historyError.map { _ in Text(L10n.ReadFailed.history) },
      footnoteColor: Palette.lossText) {
      RecordedDays(days: model.daysRead ? model.days : nil)
    }
    BackupSection()
  }
}

/// How many days are recorded, since when, and how many have candles: three across, fewer where a sheet is
/// too narrow for a word of theirs (an unfolded iPhone), and one under the other at the accessibility text
/// sizes, where a tile needs the whole row for its words.
struct RecordedDays: View {
  /// nil until the list was read: dashes, never a zero for "not known".
  let days: [DaySummary]?
  @Environment(\.dynamicTypeSize) private var typeSize

  /// How many stand side by side where they fit.
  static let across = 3

  var body: some View {
    SlotGrid(most: typeSize.isAccessibilitySize ? 1 : Self.across, least: .zero, spacing: Tokens.Space.s) {
      StatTile(value: count(days), label: L10n.Settings.recordedDays)
      StatTile(value: days?.last.map { DayText.day($0.day) } ?? Format.missing, label: L10n.Settings.firstRecordedDay)
      StatTile(value: count(days?.filter(\.hasBars)), label: L10n.Settings.daysWithBars)
    }
  }

  private func count(_ days: [DaySummary]?) -> String {
    days.map { "\($0.count)" } ?? Format.missing
  }
}

// MARK: - Advanced

private struct AdvancedSettings: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SettingsCard(L10n.Settings.botStatusInApp) {
      StatusTimes(settings: model.settings)
    }
    JobsSection()
    ConfigCard()
      .task(id: model.endpoint) { await model.refreshConfig() }
  }
}

/// How often this app reads the bot's status and when it calls one old: side by side, or one under the other
/// where a sheet is too narrow for each to keep its line (an unfolded iPhone in Spanish), so no word breaks.
/// At the accessibility text sizes always one under the other.
struct StatusTimes: View {
  let settings: SettingsV1?
  @Environment(\.dynamicTypeSize) private var typeSize

  /// How many stand side by side where they fit.
  static let across = 2

  var body: some View {
    CommandColumns(columns: typeSize.isAccessibilitySize ? 1 : Self.across) {
      StatTile(dot: Palette.accent, label: L10n.Settings.statusRefresh,
        value: settings.map { String(localized: L10n.Settings.every(Format.seconds($0.pollSeconds.value))) }
          ?? Format.missing)
      StatTile(dot: Palette.warning, label: L10n.Settings.staleAfter,
        value: settings.map { Format.seconds($0.statusStaleSeconds.value) } ?? Format.missing)
    }
  }
}

/// The design's "Bot" card: the bot's state with a power glyph, and under it the commands the state
/// allows (`BotControls`): Start while it is stopped, Pause or Resume and Stop while it runs.
private struct BotServiceCard: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SettingsCard(L10n.Common.bot) {
      HStack(spacing: Tokens.Space.m) {
        StateGlyph(SettingsTab.statusSymbol, tone: tone, label: L10n.Common.bot, live: running,
          event: model.status?.botState)
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          title.font(Tokens.Typography.body.weight(.semibold)).foregroundStyle(Palette.textPrimary)
          Text(note).font(Tokens.Typography.body).foregroundStyle(Palette.textTertiary)
        }
      }
      BotControls(place: .settings)
    }
  }

  private var stale: Bool { model.botUnheard }
  private var running: Bool { model.status?.botState == .running && !stale }

  private var tone: Tone {
    if stale { return .warning }
    switch model.status?.botState {
    case .running: return model.status?.entriesHold == nil ? .accent : .warning
    case .starting: return .info
    case .stopping, .other: return .warning
    case .stopped, nil: return .neutral
    }
  }

  /// A stale status proves nothing about the bot now, so the card says so instead of the last state.
  private var title: Text {
    guard !stale, let state = model.status?.botState else { return Text(L10n.Settings.serviceNotReported) }
    return Text(verbatim: state.title)
  }

  private var note: LocalizedStringResource {
    guard !stale, let status = model.status else { return L10n.Settings.serviceStale }
    switch status.botState {
    case .running:
      let holds = status.positions.isEmpty ? L10n.Settings.serviceFlat : L10n.Settings.serviceHolds(status.positions.count)
      // Entries held until Resume say so on the line ("Flat · new entries paused").
      return CommandCardText.heldLine(holds, status.entriesHold)
    case .starting: return L10n.Settings.serviceStarting
    case .stopping: return L10n.Settings.serviceStopping
    case .stopped: return L10n.Settings.serviceStopped
    case .other: return BotState.otherNote
    }
  }
}

/// The bot's configuration file, read-only (GET /config), as the design's card: the file and
/// whether it loads and matches what runs in its header, then one folded group per table with
/// each key's comment over its line (credentials appear only as variable names). Editing comes
/// later, behind a backup and a restart.
private struct ConfigCard: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SettingsCard(model.config.map { L10n.Settings.configFile($0.file) } ?? L10n.Settings.configuration) {
      if let config = model.config {
        if let error = config.error {
          Text(verbatim: error).font(Tokens.Typography.body).foregroundStyle(Palette.lossText)
            .fixedSize(horizontal: false, vertical: true)
        }
        ForEach(config.sections, id: \.name) { section in
          RowExpander {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
              ForEach(section.keys, id: \.key) { key in line(key) }
            }
          } label: {
            Text(verbatim: section.name.isEmpty ? String(localized: L10n.Settings.configTop) : "[\(section.name)]")
              .font(Tokens.Typography.bodyMono)
              .foregroundStyle(Palette.highlightText)
          }
        }
      } else if let error = model.configError {
        ReadFailureNote(L10n.ReadFailed.config, detail: error, standsAlone: true)
      } else {
        Skeleton(L10n.Common.loading) { SkeletonLines(Tokens.Loading.manyLines) }
      }
    } trailing: {
      if let config = model.config {
        ConfigBadges(valid: config.valid, changedSinceStart: config.changedSinceStart)
      }
    }
  }

  /// One key as the design writes it: its comment, then `key = value` in the design's colours.
  private func line(_ key: ConfigKeyV1) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      if !key.comment.isEmpty {
        Text(verbatim: Self.commentMark + key.comment)
          .foregroundStyle(Palette.textQuaternary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Text.joined(Text(verbatim: key.key).foregroundStyle(Palette.infoText),
        Text(verbatim: Self.assign).foregroundStyle(Palette.textTertiary),
        Text(verbatim: key.value).foregroundStyle(Palette.warningText))
        .textSelection(.enabled)
        .fixedSize(horizontal: false, vertical: true)
    }
    .font(Tokens.Typography.annotation)
  }

  /// TOML's comment mark and assignment, as the file writes them.
  static let commentMark = "# "
  static let assign = " = "
}

// MARK: - Jobs and session

/// A job's state as its dot shows it; a change is one pulse of the dot.
struct JobDot: Hashable {
  let tone: Tone
  let live: Bool
}

/// The design's "Today's session" (GET /jobs): today's session as a strip, times ET, or why there
/// is none today. Read while Settings is open.
struct SessionSection: View {
  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    SettingsCard(sessionTitle) {
      if let session = model.jobs?.session {
        // The now line follows the bot's clock; it moves once a minute (`SessionStrip.minute`).
        TimelineView(.periodic(from: .now, by: Tokens.Motion.clockTickSeconds)) { context in
          SessionStrip(span: SessionSpan(session), now: model.botTime(context.date),
            moving: JobsSection.stripesMove(reduceMotion: reduceMotion, model: model))
        }
      } else if let cause = model.jobs?.sessionCauseText {
        Text(verbatim: cause).font(Tokens.Typography.body).foregroundStyle(Palette.textTertiary)
      } else if let error = model.jobsError {
        ReadFailureNote(L10n.ReadFailed.jobs, detail: error, standsAlone: true)
      } else {
        Skeleton(L10n.Common.loading) { SkeletonLines(Tokens.Loading.fewLines) }
      }
    } trailing: {
      Text(L10n.Settings.timesET)
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textQuaternary)
    }
  }

  private var sessionTitle: LocalizedStringResource {
    guard let day = model.jobs?.session?.day else { return L10n.Settings.session }
    return L10n.Settings.sessionTitle(DayText.day(day))
  }
}

/// The design's "Scheduled jobs" (GET /jobs): what runs on its own on the Mac, one row each: a
/// dot in its colour (pulsing while it runs), its name, when it runs, its state and its last or
/// next time. Read while Settings is open.
struct JobsSection: View {
  @Environment(AppModel.self) private var model

  /// Days in a week; launchd numbers them 0 (or 7) Sunday, 1 Monday … 6 Saturday.
  static let week = 7
  /// Shortest run of days written as a range ("Mon–Fri") rather than a list.
  static let shortestRange = 3
  /// Joins the first and last day of a range.
  static let rangeDash = "–"

  var body: some View {
    SettingsCard(L10n.Settings.jobs) {
      if let jobs = model.jobs {
        // One arrangement for the whole list, so its columns stay in line.
        ViewThatFits(in: .horizontal) {
          rows(jobs)
          rows(jobs).environment(\.jobRowsStacked, true)
        }
      } else if let error = model.jobsError {
        ReadFailureNote(L10n.ReadFailed.jobs, detail: error, standsAlone: true)
      } else {
        Skeleton(L10n.Common.loading) { SkeletonRows(Tokens.Loading.rows, badge: true) }
      }
    } trailing: {
      Text(L10n.Settings.jobsFooter)
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textQuaternary)
    }
  }

  private func rows(_ jobs: JobsV1) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      ForEach(jobs.launchd, id: \.name) { job in launchd(job, jobs: jobs) }
      reconcile(jobs.reconcile)
      backup(jobs.backup)
      api
    }
  }

  /// Whether the session strip's planned stripes drift: an ornament that reads as "the bot is at
  /// work", so only while it is (`OrnamentGate`: running, live and fresh status, motion allowed).
  static func stripesMove(reduceMotion: Bool, model: AppModel) -> Bool {
    model.ornamentsMove(reduceMotion: reduceMotion)
  }

  /// One job: dot (its tone, and whether it pulses), name, when, state, times.
  private func row(
    _ dot: (tone: Tone, live: Bool), name: Text, when: Text, state: Text?,
    @ViewBuilder meta: () -> some View
  ) -> some View {
    JobRow(dot: JobDot(tone: dot.tone, live: dot.live), name: name, when: when, state: state, meta: meta())
  }

  /// A launchd job; the bot's own job carries the bot's state, as its status reports it. A stale
  /// status, or one the app can no longer read, proves nothing about the bot now, so it says so
  /// instead of repeating the last state.
  @ViewBuilder private func launchd(_ job: LaunchdJobV1, jobs: JobsV1) -> some View {
    let when = Text(verbatim: job.localTime + Format.itemSeparator + Self.days(job.weekdays))
    let name = Text(Self.title(job.name))
    if LaunchdJob(rawValue: job.name) == .bot {
      let unheard = jobs.botUnheard(model.response, readFailed: model.fetchError != nil)
      let running = jobs.botState == .running && !unheard
      let tone: Tone = unheard ? .warning : running ? .accent : .neutral
      let state = unheard ? String(localized: L10n.Settings.notReported)
        : jobs.botState?.title.localizedLowercase ?? String(localized: L10n.Settings.notRunning)
      row((tone, running), name: name, when: when, state: Text(verbatim: state)) {
        if running, let started = jobs.botStartedAt {
          Text(L10n.Settings.since(Self.started(started.date, now: model.botNow)))
        }
      }
    } else {
      row((.info, false), name: name, when: when, state: nil) { EmptyView() }
    }
  }

  /// When the bot started: the time alone on today's New York date, else with its day too
  /// ("Tue Nov 17 21:29"), so a start of last evening never reads as one of today.
  static func started(_ date: Date, now: Date) -> String {
    WireDate(newYorkDateOf: date) == WireDate(newYorkDateOf: now) ? Format.marketMinute(date) : BackupSection.when(date)
  }

  /// A launchd job's name in the person's language; a job this app does not know reads as
  /// "Other job", never as its launchd name.
  static func title(_ name: String) -> LocalizedStringResource {
    guard let job = LaunchdJob(rawValue: name) else { return L10n.Settings.jobOther }
    switch job {
    case .preflight: return L10n.Settings.jobPreflight
    case .bot: return L10n.Settings.jobBot
    case .watchdog: return L10n.Settings.jobWatchdog
    case .nightlyFetch: return L10n.Settings.jobNightlyFetch
    }
  }

  /// The launchd jobs the bot installs on the Mac, by their wire names in jobs-v1.
  enum LaunchdJob: String {
    case preflight, bot, watchdog
    case nightlyFetch = "nightly-fetch"
  }

  /// The next reconcile counting down while the bot answers, else when it last ran (New York time).
  private func reconcile(_ job: ReconcileJobV1) -> some View {
    let next = job.upcoming(now: model.botNow, heard: model.standingStatus != nil)
    return row((.info, next != nil), name: Text(L10n.Settings.reconcile),
      when: Text(L10n.Settings.every(Format.seconds(job.intervalSeconds.value))),
      state: Text(L10n.Settings.whileBotRuns)) {
      if let next {
        TimerPhrase(L10n.Settings.nextIn,
          timerInterval: Date.now...Date.now.addingTimeInterval(next.timeIntervalSince(model.botNow)))
      } else if let last = job.lastAt {
        Text(L10n.Settings.lastShort(Format.marketMinute(last.date)))
      } else {
        Text(verbatim: Format.missing)
      }
    }
  }

  /// The daily backup: verified with its time, or failed when the failure is newer.
  private func backup(_ job: BackupJobV1) -> some View {
    let failure = job.lastFailedAt.flatMap { failed in job.lastAt.map { failed.date > $0.date } ?? true ? failed : nil }
    let tone: Tone = failure != nil ? .loss : job.lastAt == nil ? .neutral : .profit
    let state: Text = failure.map { Text(L10n.Settings.backupFailed(Format.marketMinute($0.date))) }
      ?? (job.lastAt == nil ? Text(verbatim: Format.missing) : Text(L10n.Settings.verified))
    return row((tone, false), name: Text(L10n.Settings.backup), when: Text(L10n.Settings.daily), state: state) {
      if let at = job.lastAt {
        Text(L10n.Settings.lastShort(BackupSection.when(at.date)))
      }
    }
  }

  /// The bot's local API this app reads: always on, at the address in Bot connection.
  private var api: some View {
    let reachable = model.fetchError == nil
    let host = model.baseURL.host() ?? model.baseURL.absoluteString
    let address = model.baseURL.port.map { "\(host):\($0)" } ?? host
    return row((reachable ? .info : .loss, reachable), name: Text(L10n.Settings.jobApi),
      when: Text(L10n.Settings.alwaysOn),
      state: Text(reachable ? L10n.Settings.connected : L10n.Settings.unreachable)) {
      Text(verbatim: address)
    }
  }

  /// "Mon–Fri" for a run of days, else "Mon, Wed"; in the person's language.
  static func days(_ weekdays: [Int]) -> String {
    let symbols = Calendar.current.shortWeekdaySymbols
    // Monday first, Sunday last, as a working week reads.
    let order = Array(Set(weekdays.map { $0 % week })).sorted { ($0 + week - 1) % week < ($1 + week - 1) % week }
    guard order.allSatisfy({ symbols.indices.contains($0) }), let first = order.first, let last = order.last else {
      return weekdays.map(String.init).joined(separator: Format.listSeparator)
    }
    let contiguous = zip(order, order.dropFirst()).allSatisfy { ($0.0 + 1) % week == $0.1 }
    if contiguous && order.count >= shortestRange {
      return symbols[first] + rangeDash + symbols[last]
    }
    return order.map { symbols[$0] }.joined(separator: Format.listSeparator)
  }
}

private extension EnvironmentValues {
  /// The scheduled jobs' rows take two lines each: the sheet is too narrow for their columns.
  @Entry var jobRowsStacked = false
}

/// The columns of the scheduled jobs' list.
private enum JobColumns {
  /// Width of the name, in points (the design's 86, widened for the longer translated names).
  static let name: CGFloat = 180
  /// Width of when a job runs, in points (the design's 130).
  static let when: CGFloat = 112
}

/// One scheduled job: its dot, name, when it runs, its state and last or next time. In columns on one
/// line, or where the list has no room for them (`jobRowsStacked`) the state and the time on a line
/// under the name.
private struct JobRow<Meta: View>: View {

  @Environment(\.jobRowsStacked) private var stacked
  let dot: JobDot
  let name: Text
  let when: Text
  /// nil for a job that reports none.
  let state: Text?
  let meta: Meta

  var body: some View {
    HStack(alignment: stacked ? .firstTextBaseline : .center, spacing: Tokens.Space.s) {
      // One pulse when the job's state changes (its tone or whether it runs), never per read.
      PulseDot(dot.tone.fill, event: dot)
      if stacked { lines } else { columns }
    }
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private var columns: some View {
    nameText.frame(width: JobColumns.name, alignment: .leading)
    whenText.frame(width: JobColumns.when, alignment: .leading)
    stateText
    Spacer(minLength: Tokens.Space.s)
    metaText
  }

  private var lines: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        nameText
        Spacer(minLength: Tokens.Space.s)
        whenText
      }
      if state != nil {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          stateText
          Spacer(minLength: Tokens.Space.s)
          metaText.multilineTextAlignment(.trailing)
        }
      }
    }
  }

  private var nameText: some View {
    name.font(Tokens.Typography.bodyMono).foregroundStyle(Palette.textPrimary)
  }
  private var whenText: some View {
    when.font(Tokens.Typography.annotation).foregroundStyle(Palette.textSecondary)
  }
  private var stateText: some View {
    state.font(Tokens.Typography.body).foregroundStyle(Palette.textTertiary)
  }
  private var metaText: some View {
    meta.font(Tokens.Typography.annotation).foregroundStyle(Palette.textQuaternary)
  }
}

/// Today's session as the design's strip: the regular session in the accent; pre-market and
/// post-market in the same colour where the bot trades them, else striped and dashed, marked "not
/// traded" (without the mark from an older bot, which does not say); the minutes from the flatten
/// time to the end of the bot's day in amber, the open, last entry, flatten and close times above
/// and below, and a line at now with a dot on it, both inside the bar, clear of the labels.
///
/// Its motion, as the design's: the now line glides to each new minute (`Motion.nowGlide`), and
/// its dot sends out one ring each time now passes a mark of the session (open, last entry,
/// flatten, close): one move per real change of the time, still in between. The planned stripes
/// drift while `moving` (ornament). Under Reduce Motion everything stands at its final place.
struct SessionStrip: View {
  /// Today's span from the bot's `/jobs` session (`SessionSpan`).
  let span: SessionSpan
  let now: Date
  /// Whether the planned stripes drift: `OrnamentGate`, as `JobsSection.stripesMove` decides.
  let moving: Bool

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Height of the bar, in points.
  static let barHeight: CGFloat = 22
  /// Side of the dot on the now line, in points (the design's 10 px).
  static let nowDot: CGFloat = 10

  var body: some View {
    let flatten = span.flatten
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      StripMarks(places: [
        .init(share: span.share(span.regularOpen)), .init(share: span.share(span.lastEntry), trailing: true),
        .init(share: span.share(span.regularClose), inset: Tokens.Space.xs),
      ], above: true) {
        mark(L10n.Settings.markOpen(Format.marketMinute(span.regularOpen)), color: Palette.accentText)
        mark(L10n.Settings.markLastEntry(Format.marketMinute(span.lastEntry)), color: Palette.warningText)
        mark(L10n.Settings.markClose(Format.marketMinute(span.regularClose)), color: Palette.accentText)
      }
      bar
      StripMarks(places: [
        .init(share: span.share(flatten), trailing: true),
        .init(share: span.tradesPreMarket == false ? 0 : span.share(span.regularClose), inset: Tokens.Space.s),
      ], above: false) {
        mark(L10n.Settings.markFlatten(Format.marketMinute(flatten)), color: Palette.warningText)
        if let hint = Self.untradedHint(span) {
          mark(L10n.Settings.notTraded, color: Palette.textQuaternary)
            .hint(hint)
        }
      }
    }
    .accessibilityElement(children: .combine)
  }

  /// Which of the extended hours the bot does not trade; nil when it trades both, or does not say.
  static func untradedHint(_ span: SessionSpan) -> LocalizedStringResource? {
    guard let early = span.tradesPreMarket else { return nil }
    switch (early, span.tradesAfterHours) {
    case (true, true): return nil
    case (true, false): return L10n.Settings.notTradedAfterHours
    case (false, true): return L10n.Settings.notTradedPreMarket
    case (false, false): return L10n.Settings.notTradedHint
    }
  }

  private var bar: some View {
    let minute = SessionSpan.minute(now)
    return GeometryReader { proxy in
      let width = proxy.size.width
      let x = { (date: Date) -> CGFloat in CGFloat(span.share(date)) * width }
      let open = x(span.regularOpen)
      let close = x(span.regularClose)
      let flatten = x(span.flatten)
      ZStack(alignment: .topLeading) {
        extended(traded: span.tradesPreMarket == true).frame(width: open)
        traded.frame(width: close - open).offset(x: open)
        extended(traded: span.tradesAfterHours).frame(width: width - close).offset(x: close)
        Rectangle().fill(Palette.warning.opacity(Tokens.Opacity.faint))
          .frame(width: x(span.tradingEnd) - flatten).offset(x: flatten)
        if span.contains(minute) {
          Rectangle().fill(Palette.textPrimary)
            .frame(width: Tokens.Stroke.bold)
            .offset(x: x(minute))
            .animation(reduceMotion ? nil : Tokens.Motion.nowGlide, value: minute)
          nowDot
            .offset(x: x(minute) + (Tokens.Stroke.bold - Self.nowDot) / 2, y: (Self.barHeight - Self.nowDot) / 2)
            .animation(reduceMotion ? nil : Tokens.Motion.nowGlide, value: minute)
        }
      }
    }
    .frame(height: Self.barHeight)
  }

  /// The now line's dot, in the middle of the bar; its ring plays once per change of
  /// `phase`.
  private var nowDot: some View {
    Circle().fill(Palette.textPrimary)
      .frame(width: Self.nowDot, height: Self.nowDot)
      .eventPulse(Circle(), color: Palette.textPrimary, scale: Tokens.Motion.blipScale,
        event: span.marksPassed(at: now))
  }

  private func mark(_ text: LocalizedStringResource, color: Color) -> some View {
    Text(text)
      .font(Tokens.Typography.annotation)
      .foregroundStyle(color)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// A stretch the bot trades in.
  private var traded: some View {
    Rectangle().fill(Palette.accent.opacity(Tokens.Opacity.glow))
      .overlay(Rectangle().strokeBorder(Palette.accent, lineWidth: Tokens.Stroke.thin))
  }

  @ViewBuilder private func extended(traded trades: Bool) -> some View {
    if trades { traded } else { planned }
  }

  /// A planned stretch: the highlight's stripes inside its dashed outline, as the design's.
  private var planned: some View {
    Hatch(Palette.highlight, moving: moving)
      .overlay(Rectangle().strokeBorder(Palette.highlight,
        style: StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dashFine)))
  }
}

/// The labels of a session strip in a row above or below its bar: each starts, or with `trailing`
/// ends, at its moment on the bar, and stays inside the width, wrapping when it is longer than the
/// bar. A label that would touch one already on its line goes a line further from the bar, so a
/// narrow card or a longer language never runs two of them together.
struct StripMarks: Layout {
  /// Where a label stands: its moment's share (0 to 1) of the width, at its leading or trailing edge.
  struct Place {
    let share: Double
    /// Between the moment and a leading label's start, in points.
    var inset: CGFloat = 0
    var trailing = false
  }

  /// One place for each label, in the labels' order.
  let places: [Place]
  /// Whether the row stands above the bar, its first line lowest.
  let above: Bool

  /// Between a trailing label and its moment, and the least room between two labels on one line.
  static let gap = Tokens.Space.xs

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let sizes = Self.sizes(subviews, width: proposal.width)
    let width = proposal.width ?? sizes.reduce(0) { $0 + $1.width + Self.gap }
    let spots = Self.placements(width: width, sizes: sizes, places: places)
    return CGSize(width: width, height: Self.lineHeights(spots, sizes: sizes).reduce(0, +))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let sizes = Self.sizes(subviews, width: bounds.width)
    let spots = Self.placements(width: bounds.width, sizes: sizes, places: places)
    let heights = Self.lineHeights(spots, sizes: sizes)
    for (index, spot) in spots.enumerated() {
      let nearer = heights[..<spot.line].reduce(0, +)
      let y = above ? bounds.maxY - nearer - sizes[index].height : bounds.minY + nearer
      subviews[index].place(at: CGPoint(x: bounds.minX + spot.x, y: y), proposal: ProposedViewSize(sizes[index]))
    }
  }

  /// Each label's size on a bar `width` wide: on one line where it fits, wrapped where it does not.
  private static func sizes(_ subviews: Subviews, width: CGFloat?) -> [CGSize] {
    subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)) }
  }

  /// Each label's leading edge, and its line counted from the bar: the first where it touches none.
  static func placements(width: CGFloat, sizes: [CGSize], places: [Place]) -> [(x: CGFloat, line: Int)] {
    var lines: [[ClosedRange<CGFloat>]] = []
    return zip(sizes, places).map { size, place in
      let moment = CGFloat(place.share) * width
      let start = place.trailing ? moment - gap - size.width : moment + place.inset
      let x = min(max(start, 0), max(width - size.width, 0))
      let taken = x...(x + size.width + gap)
      if let line = lines.firstIndex(where: { !$0.contains { $0.overlaps(taken) } }) {
        lines[line].append(taken)
        return (x, line)
      }
      lines.append([taken])
      return (x, lines.count - 1)
    }
  }

  /// The height of each line, from the bar outwards: its tallest label's.
  static func lineHeights(_ spots: [(x: CGFloat, line: Int)], sizes: [CGSize]) -> [CGFloat] {
    zip(spots, sizes).reduce(into: []) { heights, label in
      let (spot, size) = label
      if spot.line == heights.count { heights.append(0) }
      heights[spot.line] = max(heights[spot.line], size.height)
    }
  }
}

/// The bot's database backup (GET /jobs) as the design's "Backup": a green check with "Backup
/// checked" and when the last one was made, or the failure when it is newer, with its error; why
/// neither is known when the bot cannot tell. How clean-up runs is the label's tooltip.
struct BackupSection: View {
  @Environment(AppModel.self) private var model

  /// Symbol of the unknown state (verified and failed draw `Symbols.passed` and `Symbols.failed`).
  static let unknownSymbol = "circle.dashed"
  /// Separates the day from the time.
  static let dayTimeSeparator = " "

  var body: some View {
    SettingsCard(L10n.Settings.backup, info: L10n.Settings.cleanup) {
      if let job = model.jobs?.backup {
        let failed = job.lastFailedAt.map { failure in job.lastAt.map { failure.date > $0.date } ?? true } ?? false
        if failed, let at = job.lastFailedAt {
          state(Symbols.failed, tone: .loss, Text(L10n.Settings.backupFailed(Self.when(at.date))), when: nil)
          if let error = job.lastFailedError {
            Text(verbatim: error).font(Tokens.Typography.body).foregroundStyle(Palette.lossText)
          }
        } else if let at = job.lastAt {
          state(Symbols.passed, tone: .profit, Text(L10n.Settings.backupVerified), when: Self.when(at.date))
        } else {
          state(Self.unknownSymbol, tone: .neutral, Text(verbatim: Format.missing), when: nil)
        }
        if let cause = job.causeText {
          Text(verbatim: cause).font(Tokens.Typography.body).foregroundStyle(Palette.warningText)
        }
      } else if let error = model.jobsError {
        ReadFailureNote(L10n.ReadFailed.jobs, detail: error, standsAlone: true)
      } else {
        Skeleton(L10n.Common.loading) { SkeletonLines(Tokens.Loading.fewLines) }
      }
    }
  }

  /// The state big beside its symbol, and when the backup was made at the trailing edge.
  private func state(_ symbol: String, tone: Tone, _ text: Text, when: String?) -> some View {
    HStack(spacing: Tokens.Space.s) {
      Image(systemName: symbol)
        .font(Tokens.Typography.symbol)
        .foregroundStyle(tone.fill)
        // Pops in as the card appears, and again when the backup's state changes (a new backup,
        // a failure): a new identity per state.
        .popIn(delay: Tokens.Motion.popStagger)
        .id(state(of: model.jobs?.backup))
      text
        .font(Tokens.Typography.heading)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: Tokens.Space.s)
      if let when {
        Text(verbatim: when)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
          .fixedSize()
      }
    }
  }

  /// What the check stands for: the newest backup or failure the bot reports. A change pops it.
  private func state(of job: BackupJobV1?) -> [WireTime?] {
    [job?.lastAt, job?.lastFailedAt]
  }

  /// "Fri Nov 13 16:20" in New York time.
  static func when(_ date: Date) -> String {
    DayText.day(WireDate(newYorkDateOf: date)) + dayTimeSeparator + Format.marketMinute(date)
  }
}
