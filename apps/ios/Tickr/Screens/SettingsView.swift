import SwiftUI
import TickrDesign
import TickrKit
import TickrScreens

/// Settings, behind the gear on Home: what the bot reports about itself, what this phone does, and
/// where the bot is. A grouped form whose sections are the design's cards, with no tab bar.
struct SettingsView: View {
  /// Symbols of the rows' icons.
  static let statusSymbol = "antenna.radiowaves.left.and.right"
  static let signOutSymbol = "rectangle.portrait.and.arrow.right"
  static let stateSymbol = "power"
  static let configSymbol = "doc.plaintext.fill"
  static let appSymbol = "app.fill"
  static let contractSymbol = "doc.text.fill"
  static let demoSymbol = "theatermasks.fill"
  static let notificationsSymbol = "bell.fill"
  static let helpSymbol = "questionmark.circle.fill"
  /// Accessibility id of the demo day switch, for the UI tests.
  static let demoDayID = "settings-demo-day"

  /// Order in which the cards rise in (`cardRise(step:)`), as on the design.
  private enum Order: Int {
    case connection = 1, brokerAccount, bot, demo, notifications, environment, session, preflight, jobs, system, help, about
  }

  /// Where its back button goes, by name: Home on the iPhone, the Overview under the iPad's sheet.
  var back = L10n.App.home

  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var confirmSignOut = false
  @State private var signIn = Container.shared.signInState()
  @State private var notifications = Container.shared.notificationPermission()
  @State private var showControl = false
  @State private var tour = Container.shared.tour()
  /// Where the demo day switch stood when it was turned (`RowPlace`).
  @State private var demoPlace = RowPlace()
  @Environment(\.dismiss) private var dismiss
  @Environment(\.prewarming) private var prewarming

  var body: some View {
    // The reader lets the tour's Settings tips scroll their section into view.
    ScrollViewReader { reader in
      Form {
        // As on the design: where the bot is, then the bot itself.
        connectionCard.cardRise(step: Order.connection.rawValue)
        // The broker account under the connection (board PBrokerAccount); a bot without the list
        // (an older one) shows none, a failed read says so on the card.
        if let accounts = model.brokerAccounts {
          BrokerAccountSection(accounts: accounts).cardRise(step: Order.brokerAccount.rawValue)
        } else if let error = model.brokerAccountsError {
          SettingsCard(BrokerAccountText.title) {
            ReadFailureNote(BrokerAccountText.readFailed, detail: error, standsAlone: true)
          }
          .cardRise(step: Order.brokerAccount.rawValue)
        }
        if let status = model.status { botCard(status).cardRise(step: Order.bot.rawValue) }

        // The demo day switch (#411), in the design's card style.
        SettingsCard(L10n.Settings.demoDay, note: L10n.Settings.demoDayFooter) {
          Toggle(isOn: Binding(get: { model.connection.demo }, set: {
            demoPlace.hold()
            model.connection = model.connection.demo($0)
          })) {
            Label { Text(L10n.Settings.demoDay) } icon: { SettingsIcon(Self.demoSymbol, tone: .warning) }
          }
          .tint(Palette.warning)
          .accessibilityIdentifier(Self.demoDayID)
          .id(Self.demoDayID)
          .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
            demoPlace.row = $0
            keepDemoSwitch(reader)
          }
        }
        .cardRise(step: Order.demo.rawValue)

        NotificationsSection().cardTour(.alerts).cardRise(step: Order.notifications.rawValue)

        if let status = model.status {
          EnvironmentSection(status: status).cardTour(.settings).cardRise(step: Order.environment.rawValue)
        }
        if model.isConfigured {
          SessionSection(session: model.settings?.session, times: model.jobs?.session,
            cause: model.jobs?.sessionCauseText, moving: SessionSection.stripesMove(reduceMotion: reduceMotion, model: model))
            .cardRise(step: Order.session.rawValue)
          PreflightSection().cardRise(step: Order.preflight.rawValue)
          JobsSection().cardRise(step: Order.jobs.rawValue)
          SystemSection().cardRise(step: Order.system.rawValue)
        }

        // Help (board IOSSystem): the first-run tour again, from the first screen.
        SettingsCard(TourWords.help) {
          Button {
            dismiss()
            tour.replay()
          } label: {
            SettingsRow(TourWords.replay, systemImage: Self.helpSymbol, tone: .highlight) {
              Image(systemName: Symbols.next)
                .font(Tokens.Typography.chevron)
                .foregroundStyle(Palette.textQuaternary)
            }
          }
          .foregroundStyle(Palette.textPrimary)
        }
        .cardRise(step: Order.help.rawValue)

        SettingsCard(L10n.Settings.about) {
          SettingsRow(L10n.Settings.app, systemImage: Self.appSymbol, tone: .accent) {
            AppVersionValue()
          }
          SettingsRow(L10n.Settings.contract, systemImage: Self.contractSymbol, tone: .info) {
            Text(L10n.Settings.contractVersion(Wire.apiVersion))
          }
        }
        .cardRise(step: Order.about.rawValue)
      }
      .tourScroll(reader, scrollView: true)
      // The cards above the switch are the bot's or the demo day's: turning it takes some away
      // and brings others, and the switch stays under the finger.
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { demoPlace.form = $0 }
      .onChange(of: model.brokerAccounts == nil) { keepDemoSwitch(reader) }
      .onChange(of: model.status == nil) { keepDemoSwitch(reader) }
      .onScrollPhaseChange { _, phase in
        if phase == .interacting { demoPlace.release() }
      }
    }
    .scrollEdgeFades()
    .scrollContentBackground(.hidden)
    .background(TickrBackground())
    .listSectionSpacing(Tokens.Space.m)
    .pushedScreen(L10n.Settings.title)
    .formBar(back: back)
    // A copy built ahead of time (`SettingsPrewarm`) reads nothing.
    .task(id: model.connection.url) { if !prewarming { await model.followAccount() } }
    .task(id: model.connection.url) { if !prewarming { await model.followJobs() } }
    .task(id: model.connection.url) { if !prewarming { await model.followBrokerAccounts() } }
    .task(id: model.connection.url) { if !prewarming { await model.refreshConfig() } }
    .botControl(isPresented: $showControl)
    .confirmationDialog(Text(Self.isPad ? L10n.SignIn.signOutIPad : L10n.SignIn.signOutIPhone),
      isPresented: $confirmSignOut, titleVisibility: .visible) {
      Button(role: .destructive) {
        Task { await model.signOut() }
      } label: {
        Text(L10n.SignIn.signOut)
      }
    } message: {
      Text(L10n.SignIn.signOutMessage)
    }
  }

  /// The bot's state as the card's row says it. A bot that went silent is never called running on
  /// its last word: off by its schedule, or not reporting. A stopped bot writes no more statuses,
  /// so its last one still holds.
  private func stateSaid(_ status: StatusV1) -> (title: String, tone: Tone) {
    // Only its first letter is a capital: "En marcha", not "En Marcha".
    let state = String(localized: status.botState.title)
    let title = state.prefix(1).localizedUppercase + state.dropFirst()
    guard status.botState != .stopped else { return (title, .neutral) }
    if let calm = model.botRun?.shortText { return (calm, .neutral) }
    guard model.response?.stale == false else { return (String(localized: L10n.Settings.notReported), .warning) }
    guard status.botState == .running else { return (title, .neutral) }
    return (title, status.entryStop ? .warning : .profit)
  }

  /// Scrolls the demo day switch back to where it stood when it was turned, if it has moved.
  private func keepDemoSwitch(_ reader: ScrollViewProxy) {
    guard let anchor = demoPlace.anchor else { return }
    reader.scrollTo(Self.demoDayID, anchor: anchor)
  }

  /// The bot as on the design: its state with what it holds and a Stop that opens bot control
  /// (where the stop is confirmed), the configuration file, then the trading gate and strategy.
  private func botCard(_ status: StatusV1) -> some View {
    SettingsCard(L10n.Settings.bot) {
      let running = status.botState == .running
      let paused = running && status.entryStop
      let said = stateSaid(status)
      // The state as a row's title, in sentence case ("Running"); amber with entries paused, which
      // its line says ("1 open · new entries paused", board PCalSettings): a longer title stacked
      // the row.
      SettingsRow(Text(verbatim: said.title), systemImage: Self.stateSymbol, tone: said.tone) {
        StatusPill(verbatim: said.title, tone: said.tone == .profit ? .accent : said.tone,
          live: running && model.response?.stale == false, event: status.botState)
      } subtitle: {
        let holds = status.positions.isEmpty ? L10n.Settings.holdsNothing : L10n.Settings.holds(status.positions.count)
        Text(paused ? CommandCardText.pausedLine(String(localized: holds)) : holds)
      }
      // The design's commands under the state (board PCalSettings): Pause new entries (or Resume)
      // and Stop bot, which opens bot control (its Stop card is held there), while it runs; Start
      // the bot's held card (preflight first) when stopped. A pause card just pressed stays until
      // it showed done.
      if running && model.canCommand || model.phase(.entryStop(on: true)) != .ready
        || model.phase(.entryStop(on: false)) != .ready {
        EntriesCard(status: status)
      }
      if running && model.canCommand {
        Button { showControl = true } label: {
          Label { Text(L10n.Control.stopBot) } icon: { Image(systemName: BotControl.stopSymbol) }
        }
        .buttonStyle(.command(.destructive))
        .accessibilityIdentifier(AccessibilityID.botControl)
        .tourTarget(.botControl)
        .fixedSize(horizontal: false, vertical: true)
        .inFlight(model.inFlight == .stopBot ? Text(OperatorCommand.stopBot.inFlightTitle) : nil)
      } else if model.startPhase != .ready
        || model.canStartBot && (status.botState == .stopped || model.response?.stale == true) {
        StartBotCard()
      }
      NavigationLink {
        ConfigView().pushedScreen()
      } label: {
        SettingsRow(L10n.Settings.configuration, systemImage: Self.configSymbol, tone: .neutral) {
          // Valid or not: a state with its word, as on both apps' Settings boards ("✓ VALID").
          if let config = model.config {
            if config.valid {
              StatusPill(L10n.Settings.configValid, systemImage: Symbols.passed, tone: .profit)
            } else {
              StatusPill(L10n.Settings.configInvalid, systemImage: Symbols.failed, tone: .loss)
            }
          }
        }
      }
      // As on the design the card holds the bot and its file; a closed trading gate is the one
      // exception, as it stops every entry (the open gate and the strategy are on Home and Lab).
      if !status.tradingGate.open {
        SettingsRow(L10n.Settings.gate, systemImage: Symbols.gateClosed, tone: EntryGate.closed.tone) {
          // The gate as a fact, the same badge as the Mac Overview's header (GATE CLOSED).
          Badge(L10n.Settings.gateClosed, tone: .warning)
        }
        InfoCaption(verbatim: ApiText.gate(status.tradingGate), tone: .warning)
      }
    }
  }

  /// The design's "Connection" (mockup v174, IOSSystem): who this phone is signed in as, the
  /// link's state, "Notifications · Off" while they are (board PushAsk: it opens the screen that
  /// asks, or the system's settings once the system was told no), and Sign Out (confirmed). A
  /// development address shows only the state.
  private var connectionCard: some View {
    SettingsCard(L10n.SignIn.connection) {
      if model.connection.signedIn {
        Text(signedInLine)
          .font(Tokens.Typography.subheadline)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      SettingsRow(L10n.Settings.status, systemImage: Self.statusSymbol, tone: connectionState.tone) {
        StatusPill(connectionState.text, tone: connectionState.tone)
      }
      if model.connection.signedIn, notifications.state == .notAsked || notifications.state == .denied {
        Button { notifications.turnOn() } label: {
          SettingsRow(L10n.Notifications.row, systemImage: Self.notificationsSymbol, tone: .warning) {
            StatusPill(L10n.Notifications.off, tone: .warning)
          } subtitle: {
            Text(L10n.Notifications.rowLine)
          }
        }
      }
      if model.connection.signedIn {
        Button(role: .destructive) { confirmSignOut = true } label: {
          Label { Text(L10n.SignIn.signOut) } icon: { SettingsIcon(Self.signOutSymbol, tone: .loss) }
        }
      }
    }
    .task { if !prewarming { await notifications.refresh() } }
  }

  /// Whether this is an iPad (the texts name the device).
  private static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

  private var signedInLine: LocalizedStringResource {
    guard let email = signIn.email else { return L10n.SignIn.signedInNoEmail }
    return Self.isPad ? L10n.SignIn.signedInIPad(email) : L10n.SignIn.signedInIPhone(email)
  }

  private var connectionState: (text: LocalizedStringResource, tone: Tone) {
    if !model.isConfigured { return (L10n.Settings.notReachable, .warning) }
    // The first minute without an answer reads as on Home: connecting, not lost.
    if model.fetchError != nil, model.connectionMessage?.reconnectsItself == true {
      return (L10n.Settings.connecting, .warning)
    }
    if model.fetchError != nil { return (L10n.Settings.notReachable, .loss) }
    if model.response == nil { return (L10n.Settings.connecting, .neutral) }
    // Off by the schedule (mockup v190, page p-off): the API answers and the bot's silence is expected.
    if model.botRun?.calm == true { return (L10n.Settings.connected, .profit) }
    if model.status == nil || model.response?.silent == true { return (L10n.Settings.notCurrent, .warning) }
    return (L10n.Settings.connected, .profit)
  }
}
