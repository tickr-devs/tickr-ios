import SwiftUI
import TickrDesign
import TickrKit
import TickrScreens
import UIKit

// The screens Settings' menu opens (boards PSetMenu, PSetBot, PSetAdv). A card alone on its screen
// has no heading: the screen's title says it.

/// The account: who is signed in, the way to the broker's accounts, and Sign Out.
struct AccountScreen: View {
  /// Symbols of the broker's and the devices' rows and of Sign Out.
  static let brokerSymbol = "building.columns.fill"
  static let devicesSymbol = "laptopcomputer.and.iphone"
  static let signOutSymbol = "rectangle.portrait.and.arrow.right"
  /// Side of the avatar, in points.
  static let avatar: CGFloat = 52
  /// Accessibility ids of the broker's row and of Sign Out, for the UI tests.
  static let brokerID = "settings.broker"
  static let devicesID = "settings.devices"
  static let signOutID = "settings.signOut"

  /// Order in which the cards rise in.
  private enum Order: Int { case identity = 1, broker, devices }

  @Environment(AppModel.self) private var model
  @State private var signIn = Container.shared.signInState()
  @State private var signingOut = false
  @State private var signedInDevices = Container.shared.signedInDevices()

  var body: some View {
    SettingsForm(L10n.Settings.account, back: L10n.Settings.title) {
      SettingsCard(nil) { identity }.cardRise(step: Order.identity.rawValue)
      // A bot without the list and the keys (an older one) has no row; a failed read says so on its screen.
      if model.showsBroker {
        SettingsCard(nil) { broker }.cardRise(step: Order.broker.rawValue)
      }
      if model.connection.signedIn {
        // As the broker's row: a bot without the list, or the demo day, has no row.
        if signedInDevices.exists { SettingsCard(nil) { devices }.cardRise(step: Order.devices.rawValue) }
        // In the section's footer: a row's rounded shape would cut the button's corners and shadow.
        Section {} footer: { signOut.listRowInsets(EdgeInsets()) }
      }
    }
    .task(id: model.connection.url) { await signedInDevices.follow(model.devicesClient) }
  }

  private var identity: some View {
    HStack(spacing: Tokens.Space.m) {
      AccountAvatar(email: model.connection.signedIn ? signIn.email : nil, side: Self.avatar)
      Group {
        if model.connection.signedIn {
          Text(verbatim: signIn.email ?? String(localized: L10n.SignIn.signedInNoEmail))
        } else {
          // A development address asks for no sign-in: the address is all there is to say.
          Text(verbatim: model.connection.address.host() ?? model.connection.address.absoluteString)
        }
      }
      .font(Tokens.Typography.headline)
      .textSelection(.enabled)
      .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.vertical, Tokens.Space.xs)
  }

  private var broker: some View {
    NavigationLink { BrokerScreen() } label: {
      SettingsRow(L10n.Settings.broker, systemImage: Self.brokerSymbol, tone: .info) {
        EmptyView()
      } subtitle: {
        if model.headline.choosesAccount {
          Text(L10n.Settings.chooseBroker).foregroundStyle(Palette.warningText)
        } else if let account = model.brokerAccounts?.accounts.first(where: \.inUse) {
          Text(verbatim: account.label + " " + BrokerAccountCard.masked(account.numberLast4))
        }
      }
    }
    .accessibilityIdentifier(Self.brokerID)
  }

  private var devices: some View {
    NavigationLink { DevicesScreen().pushedScreen() } label: {
      SettingsRow(DeviceText.title, systemImage: Self.devicesSymbol, tone: .info) {
        if let count = signedInDevices.count { Text(verbatim: String(count)).foregroundStyle(Palette.textTertiary) }
      }
    }
    .accessibilityIdentifier(Self.devicesID)
  }

  /// Held, not asked about twice: the hold is the confirmation, and the line under it says what it
  /// does.
  private var signOut: some View {
    ActionCard(Text(L10n.SignIn.signOut), done: Text(L10n.SignIn.signOut), consequence: Text(Self.outHint),
      symbol: Self.signOutSymbol, tone: .loss, press: .hold(seconds: Tokens.Hold.closeSeconds),
      phase: signingOut ? .loading : .ready, busy: Text(L10n.SignIn.signingOut)) {
      signingOut = true
      Task {
        await model.signOut()
        signingOut = false
      }
    }
    .accessibilityIdentifier(Self.signOutID)
  }

  /// Which device Sign Out signs out.
  private static var outHint: LocalizedStringResource {
    UIDevice.current.userInterfaceIdiom == .pad ? L10n.SignIn.outHintIPad : L10n.SignIn.outHintIPhone
  }
}

/// The devices signed in to the account: the shared list in this app's screen.
private struct DevicesScreen: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Screen(DeviceText.title, back: L10n.Settings.account) {
      DevicesList(client: model.devicesClient, wide: false)
    }
  }
}

/// The broker's accounts, which of them the bot trades (board PBrokerAccount), and the keys it
/// trades them with (board BrokerKeys).
private struct BrokerScreen: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SettingsForm(L10n.Settings.broker, back: L10n.Settings.account) {
      if let accounts = model.brokerAccounts {
        BrokerAccountSection(accounts: accounts)
      } else if let error = model.brokerAccountsError {
        SettingsCard(BrokerAccountText.title) { ReadFailureNote(BrokerAccountText.readFailed, detail: error, standsAlone: true) }
      }
      // A bot that holds no keys of its own shows no card.
      if let document = model.broker.document {
        SettingsCard(BrokerKeyText.title) {
          BrokerKeyPanel(BrokerKeyCard(document, running: model.status?.environment))
            .padding(.vertical, Tokens.Space.xs)
        }
      } else if let error = model.broker.error {
        SettingsCard(BrokerKeyText.title) { ReadFailureNote(BrokerKeyText.readFailed, detail: error, standsAlone: true) }
      }
    }
  }
}

/// The bot now and what can be told to it: its state with Start, Pause and Stop, the link to it,
/// today's session and the checks.
struct StatusScreen: View {
  /// Symbols of the rows' icons.
  static let stateSymbol = "power"
  static let addressSymbol = "server.rack"
  static let linkSymbol = "antenna.radiowaves.left.and.right"
  static let checkSymbol = "checkmark"

  /// Order in which the cards rise in.
  private enum Order: Int { case bot = 1, connection, session, check }

  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showControl = false

  var body: some View {
    SettingsForm(L10n.Settings.statusControl, back: L10n.Settings.title) {
      if let status = model.status { botCard(status).cardRise(step: Order.bot.rawValue) }
      connectionCard.cardRise(step: Order.connection.rawValue)
      if model.isConfigured {
        SessionSection(
          shown: SessionSection.Shown(model.jobs?.session, cause: model.jobs?.sessionCauseText, error: model.jobsError),
          moving: SessionSection.stripesMove(reduceMotion: reduceMotion, model: model))
          .cardRise(step: Order.session.rawValue)
        SettingsCard(nil) { checkRow }.cardRise(step: Order.check.rawValue)
      }
    }
    .botControl(isPresented: $showControl)
  }

  /// The bot as on the design: its state with what it holds, and the commands that state allows.
  private func botCard(_ status: StatusV1) -> some View {
    SettingsCard(L10n.Settings.bot) {
      let running = status.botState == .running
      let said = BotStateSaid.of(status, run: model.botRun, fresh: model.isFresh)
      // The state as a row's title, in sentence case ("Running"); amber with entries held, which
      // its line says ("1 open · new entries paused", board PCalSettings): a longer title stacked
      // the row.
      SettingsRow(Text(verbatim: said.title), systemImage: Self.stateSymbol, tone: said.tone) {
        StatusPill(verbatim: said.title, tone: said.tone == .profit ? .accent : said.tone,
          live: running && model.isFresh, event: status.botState)
      } subtitle: {
        let holds = status.positions.isEmpty ? L10n.Settings.holdsNothing : L10n.Settings.holds(status.positions.count)
        Text(CommandCardText.heldLine(holds, running ? status.entriesHold : nil))
      }
      // The design's commands under the state (board PCalSettings): Pause new entries (or Resume)
      // and Stop bot, which opens bot control (its Stop card is held there), while it runs; Start
      // the bot's held card (preflight first) when stopped. A command on its way stands here until
      // the bot answers, as in bot control. While the link is down they keep their places, off, and
      // say why.
      switch model.botCards {
      case .start: StartBotCard()
      case .stop: stopCard
      case .entriesAndStop:
        EntriesCard()
        stopCard
      case .none: EmptyView()
      }
      LeftNotes(besides: model.shownPresses)
    }
  }

  /// Stop bot opens bot control; once the stop is sent, its progress stands in the button's place,
  /// and while the link is down the same card, off, with the reason on it.
  @ViewBuilder private var stopCard: some View {
    let card = model.stopCard
    if card.phase == .ready, model.linkRest == nil {
      FollowedCard(card.press) {
        Button { showControl = true } label: {
          Label { Text(L10n.Control.stopBot) } icon: { Image(systemName: BotControl.stopSymbol) }
        }
        .buttonStyle(.command(.destructive))
        .disabled(!model.canCommand)
        .accessibilityIdentifier(AccessibilityID.botControl)
        .fixedSize(horizontal: false, vertical: true)
      }
    } else {
      StopBotCard { showControl = true }
    }
  }

  private var connectionCard: some View {
    SettingsCard(L10n.SignIn.connection) {
      SettingsRow(L10n.Settings.bot, systemImage: Self.addressSymbol, tone: .highlight) {
        // The demo day plays in the bot's place: its name, never an address nothing is read from.
        Text(verbatim: model.connection.showsDemo ? String(localized: L10n.Settings.demoDay)
          : model.connection.address.host() ?? model.connection.address.absoluteString)
          .font(Tokens.Typography.bodyMono)
      }
      let link = BotLink.make(model)
      SettingsRow(L10n.Settings.status, systemImage: Self.linkSymbol, tone: link.tone) {
        StatusPill(link.text, tone: link.tone)
      }
    }
  }

  private var checkRow: some View {
    let tone = model.system.map { SystemCard.morningCheck($0).tone } ?? .neutral
    return NavigationLink {
      SettingsForm(SystemText.morningCheck, back: L10n.Settings.statusControl) {
        MorningCheckSection()
        PreflightSection()
      }
    } label: {
      SettingsRow(SystemText.morningCheck, systemImage: Self.checkSymbol, tone: tone) {
        if let check = model.system?.morningCheck {
          Text(MorningCheckSection.summary(check))
            .foregroundStyle(tone == .neutral ? Palette.textTertiary : tone.text)
        }
      }
    }
  }
}

/// Where the bot trades and what still stands before live trading.
struct TradingModeScreen: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SettingsForm(L10n.Settings.mode, back: L10n.Settings.title) {
      if let status = model.status {
        EnvironmentSection(status: status, readiness: model.readiness.map(ReadinessCard.init), error: model.readinessError,
          live: model.liveControl)
      } else {
        SettingsCard(nil) { Text(BotLink.make(model).text).foregroundStyle(Palette.textTertiary) }
      }
    }
  }
}

/// The recorded days (GET /days) and the database's backup.
struct HistoryScreen: View {
  @Environment(AppModel.self) private var model
  /// The recorded days, newest first; nil until they are read.
  @State private var days: [DaySummary]?
  /// Why they could not be read, if they could not.
  @State private var failure: String?

  /// Order in which the cards rise in.
  private enum Order: Int { case days = 1, backup }

  var body: some View {
    SettingsForm(L10n.Settings.historyBackups, back: L10n.Settings.title) {
      SettingsCard(L10n.Settings.history) {
        if let days {
          figure(L10n.Settings.recordedDays, String(days.count))
          figure(L10n.Settings.firstRecordedDay, days.last.map { DayText.day($0.day) } ?? Format.missing)
          figure(L10n.Settings.daysWithBars, String(days.filter(\.hasBars).count))
        } else if let failure {
          ReadFailureNote(L10n.ReadFailed.history, detail: failure, standsAlone: true)
        } else if !model.isConfigured {
          noBot
        } else {
          Skeleton(L10n.Common.loading) { SkeletonLines(Tokens.Loading.fewLines) }
        }
      }
      .cardRise(step: Order.days.rawValue)
      SettingsCard(L10n.Settings.backup) {
        if let jobs = model.jobs {
          BackupRow(job: jobs.backup)
        } else if let error = model.jobsError {
          ReadFailureNote(L10n.ReadFailed.jobs, detail: error, standsAlone: true)
        } else if !model.isConfigured {
          noBot
        } else {
          Skeleton(L10n.Common.loading) { SkeletonLines(Tokens.Loading.fewLines) }
        }
      }
      .cardRise(step: Order.backup.rawValue)
    }
    .task(id: model.connection.url) {
      // Another address: neither the last bot's days nor its failure is this one's.
      days = nil
      failure = nil
      do {
        days = try await model.recordedDays()
      } catch {
        failure = ErrorText.describe(error)
      }
    }
  }

  /// Nothing is read without a bot's address, so nothing is on its way either.
  private var noBot: some View { Text(BotLink.make(model).text).foregroundStyle(Palette.textTertiary) }

  private func figure(_ title: LocalizedStringResource, _ value: String) -> some View {
    LabeledContent {
      Text(verbatim: value).font(Tokens.Typography.bodyMono)
    } label: {
      Text(title)
    }
  }
}

/// What is for looking into the bot rather than running it: its configuration file, its jobs and
/// its system.
struct AdvancedScreen: View {
  /// Symbols of the rows' icons.
  static let configSymbol = "doc.plaintext.fill"
  static let jobsSymbol = "clock.fill"
  static let systemSymbol = "waveform.path.ecg"

  @Environment(AppModel.self) private var model

  var body: some View {
    SettingsForm(L10n.Settings.advanced, back: L10n.Settings.title) {
      SettingsCard(nil) {
        NavigationLink { ConfigView().pushedScreen() } label: {
          SettingsRow(L10n.Settings.configuration, systemImage: Self.configSymbol, tone: .neutral) {
            if let config = model.config {
              Text(config.valid ? L10n.Settings.configValid : L10n.Settings.configInvalid)
                .foregroundStyle(config.valid ? Palette.profitText : Palette.lossText)
            }
          }
        }
        NavigationLink {
          SettingsForm(L10n.Settings.jobs, back: L10n.Settings.advanced) { JobsSection() }
        } label: {
          SettingsRow(L10n.Settings.jobs, systemImage: Self.jobsSymbol, tone: .info) { EmptyView() }
        }
        NavigationLink {
          SettingsForm(SystemText.title, back: L10n.Settings.advanced) { SystemSection() }
        } label: {
          SettingsRow(SystemText.title, systemImage: Self.systemSymbol, tone: .profit) {
            if let value = SystemRowValue.make(model.system, silent: model.botSilent) { value.text.foregroundStyle(value.color) }
          }
        }
      }
    }
  }
}

/// This build and the contract it speaks.
struct AboutScreen: View {
  /// Symbols of the rows' icons.
  static let appSymbol = "app.fill"
  static let contractSymbol = "doc.text.fill"

  var body: some View {
    SettingsForm(L10n.Settings.about, back: L10n.Settings.title) {
      SettingsCard(nil) {
        SettingsRow(L10n.Settings.app, systemImage: Self.appSymbol, tone: .accent) { AppVersionValue() }
        SettingsRow(L10n.Settings.contract, systemImage: Self.contractSymbol, tone: .info) {
          Text(L10n.Settings.contractVersion(Wire.apiVersion))
        }
      }
    }
  }
}
