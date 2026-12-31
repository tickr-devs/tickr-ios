import SwiftUI
import TickrDesign
import TickrKit
import TickrScreens

/// Settings, behind the gear on Home (board PSetMenu): a menu of screens, the account on top, then
/// what belongs to the bot, then what belongs to this app. A row says how its screen stands where
/// that is one word. The names and their order are the Mac's and the iPad's (`SettingsPages`).
struct SettingsView: View {
  /// Symbols of the rows' icons.
  static let statusSymbol = "power"
  static let rulesSymbol = "chart.xyaxis.line"
  static let modeSymbol = "shield.fill" // symbol: the environment (Sandbox, Production), not a stop
  static let notificationsSymbol = "bell.fill"
  static let historySymbol = "cylinder.split.1x2.fill"
  static let advancedSymbol = "slider.horizontal.3"
  static let demoSymbol = "theatermasks.fill"
  static let helpSymbol = "questionmark.circle.fill"
  static let aboutSymbol = "info.circle.fill"
  /// Side of the account's avatar, in points.
  static let avatar: CGFloat = 44
  /// Accessibility id of the demo day switch, for the UI tests.
  static let demoDayID = "settings-demo-day"
  /// Accessibility ids of the rows, for the UI tests.
  static let accountID = "settings.account"
  static let statusID = "settings.status"
  static let rulesID = "settings.tradingRules"
  static let modeID = "settings.mode"
  static let notificationsID = "settings.notifications"
  static let historyID = "settings.history"
  static let advancedID = "settings.advanced"
  static let aboutID = "settings.about"

  /// What the rows with a value of the bot's say when all is well: the place of a missing value.
  static var usualMode: Text { Text(BotEnvironment.sandbox.title) }
  static var usualAlerts: Text {
    let kinds = AlertKindCode.allCases.count
    return Text(L10n.Settings.alertsOn(kinds, kinds))
  }
  static var usualAdvanced: Text { Text(SystemText.allGood) }

  /// Order in which the cards rise in (`cardRise(step:)`), as on the design.
  private enum Order: Int { case account = 1, bot, app }

  @Environment(AppModel.self) private var model
  @State private var signIn = Container.shared.signInState()
  @State private var notifications = Container.shared.notificationPermission()
  @State private var tour = Container.shared.tour()
  @State private var updates = Container.shared.appUpdates()
  @Environment(\.dismiss) private var dismiss
  @Environment(\.prewarming) private var prewarming
  @Environment(\.guestSignIn) private var guestSignIn
  /// Where the screen was opened from: Home, or the sign-in.
  var back = L10n.App.home

  /// Nobody is signed in: the bot's screens have nothing to show. The tour's Settings tips stand on
  /// their rows, so while it runs they are there, on the demo day.
  private var guest: Bool { guestSignIn != nil && !tour.running }

  var body: some View {
    // The reader lets the tour's Settings tips scroll their row into view.
    ScrollViewReader { reader in
      SettingsForm(L10n.Settings.title, back: back) {
        SettingsCard(nil) {
          if guest, let guestSignIn { signInRow(guestSignIn) } else { accountRow }
        }
        .cardRise(step: Order.account.rawValue)
        if !guest { botCard.cardRise(step: Order.bot.rawValue) }
        appCard.cardRise(step: Order.app.rawValue)
      }
      .tourScroll(reader, on: .settings, scrollView: true)
    }
    .task(id: model.connection.url) { if !prewarming { await model.refreshAlerts() } }
    .task(id: model.connection.url) { if !prewarming { await model.refreshTradingRules() } }
    .task { if !prewarming, guestSignIn == nil { await notifications.refresh() } }
  }

  /// In the account's place while nobody is signed in: the way to the sign-in.
  private func signInRow(_ signIn: GuestSignIn) -> some View {
    Button {
      signIn()
    } label: {
      HStack(spacing: Tokens.Space.m) {
        AccountAvatar(email: nil, side: Self.avatar)
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(L10n.Settings.account)
            .font(Tokens.Typography.headline)
            .foregroundStyle(Palette.textPrimary)
          Text(GuestWords.notSignedIn)
            .font(Tokens.Typography.subheadline)
            .foregroundStyle(Palette.textTertiary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        Text(GuestWords.signIn)
          .font(Tokens.Typography.subheadline.weight(.semibold))
          .foregroundStyle(Palette.accentText)
        Chevron().foregroundStyle(Palette.textQuaternary)
      }
      .padding(.vertical, Tokens.Space.xs)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(Self.accountID)
  }

  private var accountRow: some View {
    NavigationLink { AccountScreen() } label: {
      HStack(spacing: Tokens.Space.m) {
        AccountAvatar(email: signedInEmail, side: Self.avatar, needsYou: model.headline.choosesAccount)
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(L10n.Settings.account).font(Tokens.Typography.headline)
          if let email = signedInEmail {
            Text(verbatim: email)
              .font(Tokens.Typography.subheadline)
              .foregroundStyle(Palette.textTertiary)
          }
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      .padding(.vertical, Tokens.Space.xs)
    }
    .accessibilityIdentifier(Self.accountID)
  }

  private var botCard: some View {
    SettingsCard(L10n.Settings.bot) {
      row(L10n.Settings.statusControl, Self.statusSymbol, status.tone, id: Self.statusID, value: Text(verbatim: status.word),
        color: status.tone == .neutral ? Palette.textTertiary : status.tone.text) { StatusScreen() }
      // Only a bot that serves its settings has the row (an older bot and the demo day do not).
      if model.tradingRules.served, model.tradingRules.rules != nil || model.tradingRules.readError != nil {
        let waiting = model.tradingRules.rules?.waitingCount ?? 0
        row(TradingRulesText.title, Self.rulesSymbol, .accent, id: Self.rulesID,
          value: waiting > 0 ? Text(TradingRulesText.waiting(waiting)) : nil,
          color: Palette.warningText) { TradingRulesScreen().pushedScreen() }
      }
      let mode = self.mode
      row(L10n.Settings.mode, Self.modeSymbol, .info, id: Self.modeID, value: mode?.text,
        usual: Self.usualMode, color: mode?.color ?? Palette.textTertiary) { TradingModeScreen() }
        .rowTour(.settings)
      let alerts = self.alerts
      row(L10n.Notifications.row, Self.notificationsSymbol, .warning, id: Self.notificationsID,
        value: alerts?.text, usual: Self.usualAlerts,
        color: alerts?.color ?? Palette.textTertiary) { NotificationsView().pushedScreen() }
        .rowTour(.alerts)
      row(L10n.Settings.historyBackups, Self.historySymbol, .highlight, id: Self.historyID) { HistoryScreen() }
      let advanced = self.advanced
      row(L10n.Settings.advanced, Self.advancedSymbol, .neutral, id: Self.advancedID, value: advanced?.text,
        usual: Self.usualAdvanced, color: advanced?.color ?? Palette.textTertiary) { AdvancedScreen() }
    }
  }

  private var appCard: some View {
    SettingsCard(L10n.Settings.thisApp) {
      Toggle(isOn: Binding(get: { model.connection.demo }, set: { model.connection = model.connection.demo($0) })) {
        Label { Text(L10n.Settings.demoDay) } icon: { SettingsIcon(Self.demoSymbol, tone: .warning) }
      }
      .tint(Palette.warning)
      .accessibilityHint(Text(L10n.Settings.demoDayFooter))
      .accessibilityIdentifier(Self.demoDayID)
      // The first-run tour again, from the first screen.
      Button {
        dismiss()
        tour.replay()
      } label: {
        ReplayTourRow(seen: tour.seen)
      }
      .foregroundStyle(Palette.textPrimary)
      row(L10n.Settings.about, Self.aboutSymbol, .accent, id: Self.aboutID,
        value: updates.shownBuild.map { Text(verbatim: $0) }) {
        AboutScreen()
      }
    }
  }

  /// One row: its screen's name, and at its end how that screen stands. `usual` keeps the place of a
  /// value the bot has not given (`KeptValue`).
  private func row<Destination: View>(
    _ title: LocalizedStringResource, _ symbol: String, _ tone: Tone, id: String, value: Text? = nil,
    usual: Text? = nil, color: Color = Palette.textTertiary, @ViewBuilder destination: @escaping () -> Destination
  ) -> some View {
    NavigationLink(destination: destination) {
      SettingsRow(title, systemImage: symbol, tone: tone) {
        KeptValue(value: value, usual: usual).foregroundStyle(color)
      }
    }
    .accessibilityIdentifier(id)
  }

  /// Who is signed in, on the demo day too; nil at a development address.
  private var signedInEmail: String? { model.connection.signedIn ? signIn.email : nil }

  private var status: SettingsStatus {
    SettingsStatus.of(model.status, link: BotLink.make(model), run: model.botRun, fresh: model.isFresh)
  }

  /// Where the bot trades; a closed gate stops every entry, so it is said instead.
  private var mode: (text: Text, color: Color)? {
    guard let status = model.status else { return nil }
    guard status.tradingGate.open else { return (Text(L10n.Settings.gateIsClosed), Palette.warningText) }
    return (Text(verbatim: ApiText.environment(status.environment)), Palette.textTertiary)
  }

  /// How many alerts reach this phone, or that its notifications are off.
  private var alerts: (text: Text, color: Color)? {
    if model.connection.signedIn, notifications.isOff { return (Text(L10n.Notifications.off), Palette.warningText) }
    guard let kinds = model.alertRouting.alerts?.kinds else { return nil }
    return (Text(L10n.Settings.alertsOn(model.alertRouting.onCount(kinds, .push), kinds.count)), Palette.textTertiary)
  }

  /// A configuration the bot cannot load comes first, then what the System screen would show.
  private var advanced: (text: Text, color: Color)? {
    if model.config?.valid == false { return (Text(L10n.Settings.configInvalid), Palette.lossText) }
    return SystemRowValue.make(model.system, silent: model.botSilent)
  }
}

/// "Show the tour again", or "Take the tour" for someone who has not seen it (`seen`): a button in a
/// list of links, so it draws the chevron they have. The chevron
/// stands beside the whole row, not in it as its value: the largest text sizes put a value under the
/// name, while the links' own chevrons stay at the end.
struct ReplayTourRow: View {
  var seen = true

  var body: some View {
    HStack(spacing: Tokens.Space.s) {
      SettingsRow(seen ? TourWords.replay : TourWords.take, systemImage: SettingsView.helpSymbol,
        tone: .highlight) { EmptyView() }
        .frame(maxWidth: .infinity, alignment: .leading)
      Chevron().foregroundStyle(Palette.textQuaternary)
    }
  }
}

/// A menu row's value, or the empty place of its usual one while there is none. At the largest text
/// sizes a value stands under its row's name: without the place the row would change its height each
/// time the demo day, which answers fewer reads, is switched, and the switch would leave the finger.
struct KeptValue: View {
  let value: Text?
  /// What the row says when all is well; nil for a row that never has a value.
  let usual: Text?

  var body: some View {
    if let value {
      value
    } else {
      usual?.hidden()
    }
  }
}

/// The System screen in a word, for the rows that lead to it.
enum SystemRowValue {
  static func make(_ system: SystemV1?, silent: Bool) -> (text: Text, color: Color)? {
    guard let system else { return nil }
    let count = SystemCard.needingALook(system, silent: silent)
    guard count > 0 else { return (Text(SystemText.allGood), Palette.textTertiary) }
    let danger = SystemCard.all(system, silent: silent).contains(.danger)
    return (Text(SystemText.needALook(count)), danger ? Palette.lossText : Palette.warningText)
  }
}

/// The bot in a word, for the menu's "Status and control" row: its state, or what stands between the
/// phone and it.
struct SettingsStatus: Equatable {
  let word: String
  let tone: Tone

  /// `run`: the bot's run by its schedule; `fresh`: the last read succeeded and the status is current.
  static func of(_ status: StatusV1?, link: BotLink, run: BotRun?, fresh: Bool) -> SettingsStatus {
    guard link == .connected, let status else { return SettingsStatus(link.text, link.tone) }
    let title = status.botState.title
    // Off by its schedule is calm; stopped otherwise trades nothing until it is started.
    guard status.botState != .stopped else { return SettingsStatus(title, run?.calm == true ? .neutral : .warning) }
    if let calm = run?.shortText { return SettingsStatus(word: calm, tone: .neutral) }
    guard fresh else { return SettingsStatus(L10n.Settings.notReported, .warning) }
    switch status.botState {
    case .running:
      return switch status.entriesHold {
      case .paused: SettingsStatus(L10n.Settings.entriesPaused, .warning)
      case .stopsRefused: SettingsStatus(L10n.Settings.entriesBlocked, .warning)
      case nil: SettingsStatus(title, .profit)
      }
    case .starting: return SettingsStatus(title, .info)
    case .stopping, .stopped, .other: return SettingsStatus(title, .warning)
    }
  }
}

private extension SettingsStatus {
  init(_ word: LocalizedStringResource, _ tone: Tone) { self.init(word: String(localized: word), tone: tone) }
}

/// The phone's link to the bot as Settings names it.
struct BotLink: Equatable {
  static let connected = BotLink(text: L10n.Settings.connected, tone: .profit)
  static let notCurrent = BotLink(text: L10n.Settings.notCurrent, tone: .warning)

  let text: LocalizedStringResource
  let tone: Tone

  /// The words while the last read has no answer; nil once it has one.
  static func words(_ link: LinkAnswer) -> BotLink? {
    switch link {
    case .connected: nil
    case .connecting: BotLink(text: L10n.Settings.connecting, tone: .neutral)
    case .reconnecting: BotLink(text: L10n.Settings.connecting, tone: .warning)
    case .unreachable: BotLink(text: L10n.Settings.notReachable, tone: .loss)
    }
  }

  @MainActor static func make(_ model: AppModel) -> BotLink {
    if !model.isConfigured { return BotLink(text: L10n.Settings.notReachable, tone: .warning) }
    let link = LinkAnswer.of(answered: model.response != nil, failed: model.fetchError != nil,
      message: model.connectionMessage)
    if let words = Self.words(link) { return words }
    // Off by the schedule (mockup v190, page p-off): the API answers and the bot's silence is expected.
    if model.botRun?.calm == true { return .connected }
    return model.status == nil || model.response?.silent == true ? .notCurrent : .connected
  }
}

/// A screen of Settings: a grouped form whose sections are the design's cards, its large title and
/// the way back, with no tab bar. While one shows, the bot's jobs, system, accounts and
/// configuration are read (`AppModel.readsSettings`).
struct SettingsForm<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.titleInBarRow) private var titleInBarRow
  /// The page's width, once it is laid out.
  @State private var width: CGFloat?
  let title: LocalizedStringResource
  let back: LocalizedStringResource
  let content: Content

  init(_ title: LocalizedStringResource, back: LocalizedStringResource, @ViewBuilder content: () -> Content) {
    self.title = title
    self.back = back
    self.content = content()
  }

  var body: some View {
    let titleWraps = ScreenBarMetrics.titleWraps(title, page: width, at: typeSize, inRow: titleInBarRow)
    Form {
      if titleWraps { FormTitle(title) }
      FormLinkMessage()
      content
    }
    .formMargins()
    .scrollEdgeFades()
    .scrollContentBackground(.hidden)
    .background(TickrBackground())
    .listSectionSpacing(Tokens.Space.m)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .pushedScreen(title)
    .pushedScreen()
    .formBar(back: back, titleInContent: titleWraps)
    .modifier(ReadsSettings())
  }
}

/// Counts the screen among Settings' own, so what they show is read while it is open
/// (`AppModel.followSettings`).
struct ReadsSettings: ViewModifier {
  @Environment(AppModel.self) private var model
  @Environment(\.prewarming) private var prewarming
  @State private var counted = false

  func body(content: Content) -> some View {
    content
      // A copy built ahead of time (`SettingsPrewarm`) reads nothing.
      .onAppear { count(!prewarming) }
      .onDisappear { count(false) }
  }

  private func count(_ on: Bool) {
    guard on != counted else { return }
    counted = on
    model.settingsScreen(shown: on)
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
    if let unheard = unheard(status, run: run, fresh: fresh) { return unheard }
    let title = String(localized: status.botState.title).sentence
    guard status.botState == .running else { return BotStateSaid(title: title, tone: .neutral) }
    return BotStateSaid(title: title, tone: status.entriesHold != nil ? .warning : .profit)
  }

  /// What is said of a bot nobody hears from now; nil while its last status holds.
  static func unheard(_ status: StatusV1, run: BotRun?, fresh: Bool) -> BotStateSaid? {
    guard status.botState != .stopped else { return nil }
    if let calm = run?.shortText { return BotStateSaid(title: calm, tone: .neutral) }
    return fresh ? nil : BotStateSaid(title: String(localized: L10n.Settings.notReported), tone: .warning)
  }
}
