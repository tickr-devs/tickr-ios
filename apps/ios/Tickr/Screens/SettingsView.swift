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
  /// The "Trading rules" row's accessibility identifier, for the UI tests.
  static let tradingRulesID = "settings.tradingRules"

  /// Order in which the cards rise in (`cardRise(step:)`), as on the design.
  private enum Order: Int {
    case connection = 1, brokerAccount, bot, demo, notifications, environment, session, preflight, jobs, system, help, about
  }

  /// Where its back button goes, by name: Home on the iPhone, the section under the iPad's sheet.
  var back = L10n.App.home

  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var confirmSignOut = false
  @State private var signIn = Container.shared.signInState()
  @State private var notifications = Container.shared.notificationPermission()
  @State private var showControl = false
  @State private var tour = Container.shared.tour()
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
        // The keys the bot trades those accounts with; a bot that holds none of its own shows no card.
        if let document = model.broker.document {
          SettingsCard(BrokerKeyText.title) {
            BrokerKeyPanel(BrokerKeyCard(document, running: model.status?.environment))
              .padding(.vertical, Tokens.Space.xs)
          }
          .cardRise(step: Order.brokerAccount.rawValue)
        } else if let error = model.broker.error {
          SettingsCard(BrokerKeyText.title) { ReadFailureNote(BrokerKeyText.readFailed, detail: error, standsAlone: true) }
            .cardRise(step: Order.brokerAccount.rawValue)
        }
        if let status = model.status { botCard(status).cardRise(step: Order.bot.rawValue) }

        // The demo day switch (#411), in the design's card style.
        SettingsCard(L10n.Settings.demoDay, note: L10n.Settings.demoDayFooter) {
          Toggle(isOn: Binding(get: { model.connection.demo }, set: { model.connection = model.connection.demo($0) })) {
            Label { Text(L10n.Settings.demoDay) } icon: { SettingsIcon(Self.demoSymbol, tone: .warning) }
          }
          .tint(Palette.warning)
          .accessibilityIdentifier(Self.demoDayID)
        }
        .cardRise(step: Order.demo.rawValue)

        NotificationsSection().cardTour(.alerts).cardRise(step: Order.notifications.rawValue)

        if let status = model.status {
          EnvironmentSection(status: status, readiness: model.readiness.map(ReadinessCard.init), error: model.readinessError)
            .cardTour(.settings).cardRise(step: Order.environment.rawValue)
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
    .task(id: model.connection.url) { if !prewarming { await model.refreshTradingRules() } }
    .task(id: model.connection.url) { if !prewarming { await model.followReadiness() } }
    .task(id: model.connection.url) { if !prewarming { await model.followBroker() } }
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

  /// The bot as on the design: its state with what it holds and a Stop that opens bot control
  /// (where the stop is confirmed), the configuration file, then the trading gate and strategy.
  private func botCard(_ status: StatusV1) -> some View {
    SettingsCard(L10n.Settings.bot) {
      let running = status.botState == .running
      let hold = running ? status.entriesHold : nil
      let said = BotStateSaid.of(status, run: model.botRun, fresh: model.isFresh)
      // The state as a row's title, in sentence case ("Running"); amber with entries paused, which
      // its line says ("1 open · new entries paused", board PCalSettings): a longer title stacked
      // the row.
      SettingsRow(Text(verbatim: said.title), systemImage: Self.stateSymbol, tone: said.tone) {
        StatusPill(verbatim: said.title, tone: said.tone == .profit ? .accent : said.tone,
          live: running && model.isFresh, event: status.botState)
      } subtitle: {
        let holds = status.positions.isEmpty ? L10n.Settings.holdsNothing : L10n.Settings.holds(status.positions.count)
        Text(CommandCardText.heldLine(holds, hold))
      }
      // The design's commands under the state (board PCalSettings): Pause new entries (or Resume)
      // and Stop bot, which opens bot control (its Stop card is held there), while it runs; Start
      // the bot's held card (preflight first) when stopped. A command on its way stands here until
      // the bot answers, as in bot control.
      let runs = model.isFresh || model.desk.busy
      switch model.botCards {
      case .start: StartBotCard()
      case .stop: stopCard
      case .entriesAndStop:
        if runs {
          EntriesCard()
          stopCard
        }
      case .none: EmptyView()
      }
      LeftNotes(besides: model.botCards == .entriesAndStop && !runs ? [] : model.shownPresses)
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
      // Only a bot that serves its settings has the row (an older bot and the demo day do not).
      if model.tradingRules.served, model.tradingRules.rules != nil || model.tradingRules.readError != nil {
        NavigationLink {
          TradingRulesScreen().pushedScreen()
        } label: {
          SettingsRow(TradingRulesText.title, systemImage: TradingRulesRowLine.symbol, tone: .accent) {
            EmptyView()
          } subtitle: {
            TradingRulesRowLine(model.tradingRules)
          }
        }
        .accessibilityIdentifier(Self.tradingRulesID)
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

  /// Stop bot opens bot control; once the stop is sent, its progress stands in the button's place.
  @ViewBuilder private var stopCard: some View {
    let card = model.stopCard
    if card.phase == .ready {
      FollowedCard(card.press) {
        Button { showControl = true } label: {
          Label { Text(L10n.Control.stopBot) } icon: { Image(systemName: BotControl.stopSymbol) }
        }
        .buttonStyle(.command(.destructive))
        .disabled(!model.canCommand)
        .accessibilityIdentifier(AccessibilityID.botControl)
        .tourTarget(.botControl)
        .fixedSize(horizontal: false, vertical: true)
      }
    } else {
      StopBotCard { showControl = true }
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

  /// The status row's words while the last read has no answer; nil once it has one.
  static func words(_ link: LinkAnswer) -> (text: LocalizedStringResource, tone: Tone)? {
    switch link {
    case .connected: nil
    case .connecting: (L10n.Settings.connecting, .neutral)
    case .reconnecting: (L10n.Settings.connecting, .warning)
    case .unreachable: (L10n.Settings.notReachable, .loss)
    }
  }

  private var connectionState: (text: LocalizedStringResource, tone: Tone) {
    if !model.isConfigured { return (L10n.Settings.notReachable, .warning) }
    let link = LinkAnswer.of(answered: model.response != nil, failed: model.fetchError != nil,
      message: model.connectionMessage)
    if let words = Self.words(link) { return words }
    // Off by the schedule (mockup v190, page p-off): the API answers and the bot's silence is expected.
    if model.botRun?.calm == true { return (L10n.Settings.connected, .profit) }
    if model.status == nil || model.response?.silent == true { return (L10n.Settings.notCurrent, .warning) }
    return (L10n.Settings.connected, .profit)
  }
}

/// The bot's state as the Settings card's row says it. A bot nobody hears from now is never called
/// running on its last word: off by its schedule, or not reporting. A stopped bot writes no more
/// statuses, so its last one still holds.
struct BotStateSaid: Equatable {
  let title: String
  let tone: Tone

  /// `run`: the bot's run by its schedule; `fresh`: the last read succeeded and the status is current.
  static func of(_ status: StatusV1, run: BotRun?, fresh: Bool) -> BotStateSaid {
    let title = String(localized: status.botState.title).localizedCapitalized
    guard status.botState != .stopped else { return BotStateSaid(title: title, tone: .neutral) }
    if let calm = run?.shortText { return BotStateSaid(title: calm, tone: .neutral) }
    guard fresh else { return BotStateSaid(title: String(localized: L10n.Settings.notReported), tone: .warning) }
    guard status.botState == .running else { return BotStateSaid(title: title, tone: .neutral) }
    return BotStateSaid(title: title, tone: status.entriesHold != nil ? .warning : .profit)
  }
}
