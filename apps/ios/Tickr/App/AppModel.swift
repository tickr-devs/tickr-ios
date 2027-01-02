import Foundation
import Observation
import TickrDesign
import TickrKit
import TickrScreens
import UIKit

enum AppTab: Hashable { case home, positions, chart, activity, lab }

extension AppTab {
  /// The tab a Live Activity button opens.
  init(_ link: AppLink) {
    switch link {
    case .positions: self = .positions
    case .chart: self = .chart
    case .activity: self = .activity
    }
  }
}

/// A short message shown over the screen after a command (queued, done, refused, not sent).
struct Notice: Identifiable, Equatable {
  enum Tone: Equatable { case info, success, failure }

  let id = UUID()
  let text: String
  /// A second line under the text, smaller; nil without one.
  let detail: String?
  let tone: Tone
  /// What VoiceOver reads out: the text, then the second line.
  var spoken: String { [text, detail].compactMap(\.self).joined(separator: Self.pause) }
  /// Between the two: a pause.
  static let pause = ". "

  init(_ text: LocalizedStringResource, detail: String? = nil, tone: Tone) {
    self.text = String(localized: text)
    self.detail = detail
    self.tone = tone
  }
}

/// Polls GET /status while the app is on screen and queues operator commands. The phone shows what
/// the bot wrote; it never decides anything and never talks to the broker.
@MainActor
@Observable
final class AppModel {
  var connection = Connection.load() {
    didSet {
      guard connection != oldValue else { return }
      connection.save()
      // The sign-in takes the screens' place: they come back without Settings over them.
      if connection.needsSignIn { settingsShown = false }
      restart()
    }
  }
  private(set) var response: StatusResponseV1? {
    didSet { handSale.follow(response?.status) }
  }
  /// The positions whose "Did you sell it by hand?" was answered "I did not sell it".
  var handSale = HandSaleAnswers()
  /// The /status reads that failed in a row since the last answer (`ReadFailures`).
  private(set) var reads = ReadFailures()
  /// Why /status can't be read, once that is more than one passing failure; nil after an answer.
  var readFailure: ReadFailure? { reads.shown }
  /// When /status last answered, on this phone's clock; nil until it answers at this address.
  private(set) var lastReadAt: Date?
  /// When the poll reads /status next (this phone's clock): the connection card counts down to it.
  private(set) var nextReadAt: Date?
  /// The last failure's technical text (Settings, preflight); screens say `connection` instead.
  var fetchError: String? { readFailure?.detail }
  /// The bot's configuration (GET /settings): risk limits and session. Read once per address.
  private(set) var settings: SettingsV1?
  /// Why the settings could not be read, if they could not.
  private(set) var settingsError: String?
  /// The API start (`StatusResponseV1.apiStartedAt`) the settings were read after: a new one reads them again.
  @ObservationIgnored private var settingsReadFor: WireTime?
  /// The bot's last broker read (GET /account), read while Settings is on screen.
  private(set) var account: AccountResponseV1?
  /// Why the broker read could not be fetched, if it could not.
  private(set) var accountError: String?
  /// The broker key's accounts and the one the bot trades (GET /broker-accounts), read while
  /// Settings is on screen.
  private(set) var brokerAccounts: BrokerAccountsV1?
  /// Why the accounts could not be read, if they could not.
  private(set) var brokerAccountsError: String?
  /// The checks before live trading (GET /readiness), read while Settings is on screen.
  private(set) var readiness: ReadinessV1?
  /// Why the checks could not be read, if they could not.
  private(set) var readinessError: String?
  /// The broker keys and live trading (GET /broker), read while a screen shows them.
  let broker = BrokerDesk()
  /// What runs on its own on the Mac (GET /jobs), read while Settings is on screen.
  private(set) var jobs: JobsV1?
  /// Why the jobs could not be read, if they could not.
  private(set) var jobsError: String?
  /// The System card (GET /system), read with the jobs while Settings is on screen.
  private(set) var system: SystemV1?
  /// Why the System card could not be read, if it could not.
  private(set) var systemError: String?
  /// The notification settings (GET /alerts) and the owner's changes on their way, read while
  /// Settings is on screen.
  let alertRouting = AlertRouting()
  /// The bot's trading rules and the owner's change on its way ("Trading rules").
  let tradingRules = TradingRulesStore()
  /// The bot day whose jobs were read for the headline's countdown (today's session); nil until
  /// they are, so a failed read is tried again at the next status.
  @ObservationIgnored private var jobsReadDay: WireDate?
  /// A start of the bot job is on its way to the Mac.
  private(set) var botStarting = false
  /// The bot's configuration file as on disk (GET /config), read when its page opens.
  private(set) var config: ConfigV1?
  /// Why it could not be read, if it could not.
  private(set) var configError: String?
  /// The day every tab shows: nil = today, live; else a recorded past day. One day for the whole
  /// app, as on the Mac: Home's day button and swipe set it (the iPhone picks the day on Home
  /// only, board PHomeHeader), and every tab that shows a day's data reads this one (Home showed
  /// yesterday's P&L over nothing while every other tab stayed on today).
  var selectedDay: WireDate? {
    didSet {
      guard selectedDay != oldValue else { return }
      dayChanged()
      // Positions are today's alone: a recorded day has no such tab.
      if !AppTab.shown(live: isLive).contains(selectedTab) { selectedTab = .home }
    }
  }
  /// The shown day's flow (GET /flow): stage counts and stops, read while Home is on screen.
  private(set) var flow: FlowV1?
  /// When the flow was read, whether its latest read failed and when the next is due (the
  /// funnel's strip, board CardStale).
  private(set) var flowRead = CardRead()
  /// Why the flow could not be read, if it could not.
  var flowError: String? { flowRead.failure }
  /// Today's skipped signals (GET /skipped), read with the flow: where a refused symbol stopped.
  private(set) var skipped: SkippedV1?
  /// The shown day's watched symbols and latest calculated size (GET /watching), read with the flow;
  /// nil until read, so the Risk room never says "no entry" for a day it has not read.
  private(set) var watching: WatchingV1?
  /// Today's symbols by the stage they got to (GET /symbols), read with the flow.
  private(set) var symbols: SymbolsV1?
  /// Why the symbols could not be read, if they could not.
  private(set) var symbolsError: String?
  /// Today's fast movers (GET /movers), read with the flow.
  private(set) var movers: MoversV1?
  /// The same for the fast movers.
  private(set) var moversRead = CardRead()
  /// Why the fast movers could not be read, if they could not.
  var moversError: String? { moversRead.failure }
  /// The day the last /flow answer (or failure) was for; until it is today the flow is pending.
  private(set) var flowAnsweredDay: WireDate?
  private(set) var sending = false
  /// The command being sent, while it is: its button shows the spinner (`.inFlight`).
  private(set) var inFlight: OperatorCommand?
  /// The sent commands followed to the bot's own answer, for their cards (`CommandDesk`).
  @ObservationIgnored @Injected(\.commandDesk) var desk
  /// Reads the System card while a start is followed (`followStart`).
  @ObservationIgnored private var startWatch: Task<Void, Never>?
  /// The close-and-stop the bot reports, followed across reads for its steps' times and its
  /// refusal (`StopWatch`, the bot-control sheet's steps).
  private(set) var stopWatch = StopWatch()
  /// The sales the notice of a finished close names together.
  @ObservationIgnored private var soldTogether = SoldTogether()
  /// The working entries followed across reads, for "Cancelled at broker" (`EntryCancelWatch`).
  private(set) var entryWatch = EntryCancelWatch()
  var notice: Notice?
  var selectedTab: AppTab = .home {
    // The line a ticker tap picked is marked while Activity shows it, until the tab is left.
    didSet {
      if selectedTab != .activity {
        journalFocus = nil
        journalReveal = false
      }
      if selectedTab != .lab { refusalsReveal = false }
      // A tab only today has (a link to the open positions) opens today.
      if !AppTab.shown(live: isLive).contains(selectedTab) { selectedDay = nil }
    }
  }
  /// The event a tap on Home's ticker opened Activity at: its pane shows it, its line marked.
  private(set) var journalFocus: Board.Event?
  /// Whether the tap's request to bring that line into view is not yet met: met once, so the
  /// pane does not scroll back to it each time it reappears.
  private(set) var journalReveal = false
  /// Whether the Lab was opened at its count of refused entries and has not yet brought it into view.
  private(set) var refusalsReveal = false
  /// Centre of Home's wordmark on screen (global coordinates), where the opening animation lands;
  /// the sign-in's wordmark while the phone has no sign-in. Observed: the flight re-aims when it
  /// changes (`LaunchHandoff`).
  var homeMarkCentre: CGPoint?
  /// The height of the wordmark the opening lands on: Home's, or the sign-in's.
  @ObservationIgnored var homeMarkHeight = Tokens.Size.wordmark
  var selectedSymbol: String?
  /// Settings is open: pushed on Home on the iPhone screens, a sheet of pages over the Mac screens.
  /// One for both, so folding or unfolding a Duo keeps it open.
  var settingsShown = false

  /// How far the bot's clock is ahead of this phone's, from the last status's `served_at`. The
  /// bot's clock decides what "today" is: the phone's clock can drift, and `tickr demo` plays a
  /// past day on a clock of its own.
  private(set) var botClockOffset: TimeInterval = 0
  /// The bot's stamps behind `botClockOffset`.
  @ObservationIgnored private var botClock = BotClock()

  @ObservationIgnored private var pollTask: Task<Void, Never>?
  /// The read of a newly shown day; another day cancels it.
  @ObservationIgnored private var dayRead: Task<Void, Never>?
  @ObservationIgnored private var quotesTask: Task<Void, Never>?
  @ObservationIgnored private var dayTurnTask: Task<Void, Never>?
  /// The bot's live quotes (GET /quotes), read every `settings.quotes_poll_seconds` while the app
  /// runs: every live price the app shows comes from here.
  @ObservationIgnored @Injected(\.liveQuotes) var quotes
  /// Sends this phone's push tokens to the bot once a status read there has answered.
  @ObservationIgnored @Injected(\.pushRegistrar) private var pushRegistrar
  /// The current moment (Container.now; tests pin it).
  @ObservationIgnored @Injected(\.now) private var now
  /// The idempotency key of each command whose send lost its answer (backlog A3), kept until the
  /// API's receipt says whether it was queued and used again if the owner presses it again. In
  /// the app's one store (`CommandKeyStore`): on iPad the Mac screens' model sends from the
  /// same keys, so a press after a lost send is never a second send under a new key.
  @ObservationIgnored @Injected(\.commandKeys) private var keyStore
  private var keys: CommandKeys {
    get { keyStore.keys }
    set { keyStore.keys = newValue }
  }
  /// Counts connections: every answer is applied only while the connection it was asked on is
  /// still this one (backlog A4), so a late answer from the address before never shows as this one's.
  @ObservationIgnored private var link = 0
  /// Seconds between reads until the first answer gives the server's poll_seconds.
  static let initialPollSeconds = 3.0
  /// Shortest wait between two reads, whatever the server asks for.
  static let minimumPollSeconds = 1.0
  /// Seconds between two reads of the live flow (screener passes and decisions change it).
  static let flowSeconds = 15.0
  /// Seconds between two reads of the day's cards and of the quotes while nothing moves them: a
  /// recorded past day (its answers are settled), or the bot resting by its schedule.
  static let restSeconds = 60.0

  var status: StatusV1? { response?.status }
  /// This moment on the bot's clock.
  var botNow: Date { botTime(now()) }
  /// The moment prices are judged at, on the bot's clock: now while the link is live; while it is
  /// down, the last answer's, so the screens keep the figures as of then (board PSockConn,
  /// variant D: "prices as of 10:42") instead of dropping them to "—" a few seconds into the cut.
  var pricesAt: Date { connectionMessage?.lastAnswer.map(botTime) ?? botNow }
  /// A moment of this phone's clock (a TimelineView's tick) on the bot's clock.
  func botTime(_ local: Date) -> Date { local.addingTimeInterval(botClockOffset) }
  /// Whether `marks` are current on the bot's clock, within the status stale limit of its
  /// settings; unknown settings prove nothing, so the marks are then not current.
  func isCurrent(_ marks: PositionMarks) -> Bool {
    guard let settings else { return false }
    let limit = NSDecimalNumber(decimal: settings.statusStaleSeconds.value).doubleValue
    return marks.isFresh(now: pricesAt, staleSeconds: limit)
  }
  /// The bot's trading day: today in New York on the bot's clock.
  var today: WireDate { WireDate(newYorkDateOf: botNow) }
  /// The day every tab shows: the picked past day, else today.
  var shownDay: WireDate { selectedDay ?? today }
  /// Today is shown, live from the status.
  var isLive: Bool { selectedDay == nil }
  var isConfigured: Bool { connection.url != nil }

  var headline: Headline {
    guard isConfigured else {
      return Headline(text: String(localized: L10n.Connect.notConnected), severity: .attention)
    }
    return botDown ?? Headline.make(response: response, readFailed: readFailure != nil, run: botRun, now: botNow)
  }

  /// The headline of a stopped, silent or unknown-state bot (board PUnattended); nil otherwise, and
  /// while the link is down, when the header speaks.
  private var botDown: Headline? {
    guard readFailure == nil else { return nil }
    return Headline.botDown(response: response, run: botRun, now: botNow)
  }

  /// Open positions nobody watches, on the live day over a live link: every tab but Home then says
  /// so in Home's own pill.
  var unattended: Unattended? { Unattended.make(standingAnswer) }

  /// The bot's last answer while it speaks for now: on the live day, over a live link.
  private var standingAnswer: StatusResponseV1? { isLive && readFailure == nil ? response : nil }

  /// Every tab but Home, and Risk, repeats Home's alarm: positions nobody watches, or one without a stop.
  var alarmsEverywhere: Bool { unattended != nil || standingAnswer?.stopAlarmEverywhere == true }

  /// No new price comes from the bot (TickrKit `StatusResponseV1.pricesStand`), so nothing is "live".
  var pricesStand: Bool { isLive && response?.pricesStand == true }

  /// The bot's run by its schedule (TickrKit `BotRun`): off, starting or silent; nil while the
  /// schedule is unknown or the last status holds a position or an entry order.
  var botRun: BotRun? {
    let staleSeconds = settings.map { NSDecimalNumber(decimal: $0.statusStaleSeconds.value).doubleValue }
    return BotRun.make(response: response, staleSeconds: staleSeconds, now: botNow)
  }

  /// The bot is off by its schedule (or just starting): its last status is the last session's,
  /// so only the headline speaks ("Bot is off until Mon 04:00 ET"); that session's events, its
  /// entry block and the status's staleness are history, not news (never
  /// "Entries blocked: The bot is stopped." and a FENCE "shutting down" event under
  /// the calm weekend headline).
  var restsBySchedule: Bool { botRun?.calm == true }

  /// The bot is silent when it should answer, so nothing it last read is known to hold now.
  var botSilent: Bool { response?.silentUnexpectedly(run: botRun) == true }

  /// How far the last status can be trusted now (TickrKit `StatusAge`); nil before the first.
  var statusAge: StatusAge? {
    StatusAge.of(response, readFailed: fetchError != nil, offBySchedule: restsBySchedule)
  }
  /// What is known of the bot now (TickrKit `BotHearing`); nil before the first status.
  var hearing: BotHearing? {
    response?.hearing(readFailed: fetchError != nil, offBySchedule: restsBySchedule)
  }

  /// What every screen says about the link to the bot: last known data under a banner, or an
  /// empty state when nothing was read (TickrKit `ConnectionState`).
  var connectionState: ConnectionState {
    ConnectionState.make(configured: isConfigured, response: response, failure: readFailure, lastSuccess: lastReadAt)
  }

  /// Seconds between two reads of /status: the server's poll_seconds once it answered.
  var pollSeconds: Double {
    let asked = response.map { NSDecimalNumber(decimal: $0.pollSeconds.value).doubleValue } ?? Self.initialPollSeconds
    return max(asked, Self.minimumPollSeconds)
  }

  /// What the apps say about the link (board ConnState), counting down to the next read. Its
  /// countdown and times follow the clock in the views; this follows the reads. Nothing while nobody
  /// is signed in: there is no link to tell of, and Settings' account row says so itself.
  var connectionMessage: ConnectionMessage? {
    guard !connection.needsSignIn else { return nil }
    let facts = LinkFacts(reads: reads, nextRead: nextReadAt, host: connection.url?.host() ?? "",
      device: SignInDevice.current.connectionDevice)
    return connectionState.message(facts, response: response, now: nextReadAt ?? now())
  }

  /// Seconds before the poll reads /status again (`pollSeconds`, or the end of a wait the bot
  /// asked for, never sooner), noted for the connection card's countdown.
  private func pauseBeforeNextRead() -> Double {
    let pause = reads.pause(poll: pollSeconds, now: now())
    nextReadAt = now().addingTimeInterval(pause)
    return pause
  }

  /// The last read succeeded and the bot's status is current.
  var isFresh: Bool { status != nil && response?.stale == false && fetchError == nil }

  /// The status is fresh and written today on the bot's clock: the app shows the live day.
  var showsLiveStatus: Bool { Self.showsLiveDay(status, fresh: isFresh, today: today) }

  /// Whether `status`, read `fresh`, is of `today`.
  nonisolated static func showsLiveDay(_ status: StatusV1?, fresh: Bool, today: WireDate) -> Bool {
    guard let status else { return false }
    return fresh && WireDate(newYorkDateOf: status.writtenAt.date) == today
  }

  /// Commands are offered, and sent, only while the status is fresh and no command is in flight.
  var canCommand: Bool { isFresh && !sending && !linkLost }

  /// The bot cannot be reached, by the reads or by a send and a read that both failed.
  var linkLost: Bool { fetchError != nil || reads.restsCommands }

  func start() {
    guard pollTask == nil else { return }
    dayTurnTask = followDayTurn()
    if let socket = liveSocket {
      // Signed in: the status and the quotes are read when the bot pushes a change of them.
      let client = client
      pollTask = Task { [weak self] in
        await socket.follow(LiveOwner.status, { [client.statusWatch] }, read: { [weak self] in await self?.refresh() })
      }
      quotesTask = Task { [weak self] in
        await socket.follow(LiveOwner.quotes, { [client.quotesWatch] }, read: { [weak self] in await self?.refreshQuotes() })
      }
      return
    }
    // The demo day, or an address without a sign-in: read on a timer.
    pollTask = Task { [weak self] in
      while !Task.isCancelled {
        guard let self else { return }
        await self.refresh()
        try? await Task.sleep(for: .seconds(self.pauseBeforeNextRead()))
      }
    }
    quotesTask = Task { [weak self] in
      while !Task.isCancelled {
        guard let self else { return }
        // No session, no new prices: the quotes are read again once the bot is up.
        // Looks again at the status's pace, so the quotes follow the session's start at once.
        guard !self.restsBySchedule else {
          try? await Task.sleep(for: .seconds(self.pollSeconds))
          continue
        }
        await self.refreshQuotes()
        // Until the settings say how often (an older API has no /quotes), wait as the status does.
        try? await Task.sleep(for: .seconds(LiveQuotes.pollSeconds(self.settings) ?? self.pollSeconds))
      }
    }
  }

  func stop() {
    pollTask?.cancel()
    pollTask = nil
    quotesTask?.cancel()
    quotesTask = nil
    dayTurnTask?.cancel()
    dayTurnTask = nil
  }

  /// Reads the bot's live quotes once, when its API has them; nothing without an address.
  func refreshQuotes() async {
    guard let url = connection.url, LiveQuotes.pollSeconds(settings) != nil else { return }
    await quotes.refresh(Container.shared.apiClient(connection.endpoint(for: url)))
  }

  /// The live price of `symbol` now, from the bot's quotes; nil when there is none (`LivePrice`), and
  /// on a recorded day, whose rows keep their own prices.
  func livePrice(_ symbol: String) -> LivePrice? {
    guard isLive else { return nil }
    return quotes.price(symbol, now: pricesAt, settings: settings)
  }

  /// The commands and keys kept for both layouts' models belong to the address read now.
  private func useServer() {
    if let url = connection.url { keyStore.use(url) }
    desk.use(connection.url)
  }

  private func restart() {
    stop()
    link += 1
    // Keys and queued commands of the address before mean nothing at this one.
    useServer()
    entryWatch.forget()
    soldTogether.forget()
    startWatch?.cancel()
    response = nil
    reads = ReadFailures()
    lastReadAt = nil
    botClockOffset = 0
    botClock = BotClock()
    settings = nil
    settingsError = nil
    quotes.clear()
    account = nil
    accountError = nil
    brokerAccounts = nil
    brokerAccountsError = nil
    readiness = nil
    readinessError = nil
    broker.reset()
    jobs = nil
    jobsError = nil
    jobsReadDay = nil
    system = nil
    systemError = nil
    alertRouting.clear()
    tradingRules.clear()
    config = nil
    configError = nil
    flow = nil
    flowRead = CardRead()
    skipped = nil
    watching = nil
    symbols = nil
    symbolsError = nil
    movers = nil
    moversRead = CardRead()
    flowAnsweredDay = nil
    selectedDay = nil
    start()
  }

  /// A tap on Home's ticker: Activity opens on today at `event`, a refused entry among the signals
  /// not taken, anything else in the journal with its line marked (`ActivityView`).
  func showInActivity(_ event: Board.Event) {
    selectedDay = nil
    selectedTab = .activity
    journalFocus = event
    journalReveal = true
  }

  /// The ticker's line was brought into view.
  func journalRevealed() {
    journalReveal = false
  }

  /// "22 blocked by 5 rules": the Lab opens at the count of those refusals, on the day they are of.
  /// `resting`: the last session Activity lists in place of a closed day's status, which the Lab
  /// would show instead: asked for by name, it becomes the shown day.
  func showRefusals(resting: WireDate? = nil) {
    if let resting { selectedDay = resting }
    selectedTab = .lab
    Container.shared.openPlaces().labShown = true
    refusalsReveal = true
  }

  /// The Lab brought the count into view.
  func refusalsRevealed() {
    refusalsReveal = false
  }

  /// Another day is shown: what was read of the day before goes at once (the screens show the
  /// new day's loading state, never the old day's figures under the new day), and its flow,
  /// skipped signals, symbols and fast movers are read now.
  private func dayChanged() {
    flow = nil
    flowRead = CardRead()
    skipped = nil
    watching = nil
    symbols = nil
    symbolsError = nil
    movers = nil
    moversRead = CardRead()
    dayRead?.cancel()
    dayRead = Task { await refreshFlow() }
  }

  /// Follows the turn of the day until cancelled.
  func followDayTurn() -> Task<Void, Never> {
    Task { [weak self] in
      await DayTurn.follow { [weak self] in
        self?.dropOtherDays()
        return self?.botNow
      }
    }
  }

  /// Midnight passed while today is shown: what was read of the day before goes, as for a picked day.
  private func dropOtherDays() {
    let shown: [(any DayDocument)?] = [flow, skipped, watching, symbols, movers]
    if shown.contains(where: { $0.map { $0.documentDay != shownDay } ?? false }) { dayChanged() }
  }

  func refresh() async {
    await readStatus()
  }

  /// Reads /status once. True only when this very read answered, on the connection still shown,
  /// with a current status: what a command needs right before it is sent (backlog A4). A failed
  /// read is false even while `ReadFailures` still hides it as a passing blip.
  @discardableResult
  private func readStatus() async -> Bool {
    guard let url = connection.url else {
      response = nil
      reads = ReadFailures()
      return false
    }
    useServer()
    let asked = link
    let fresh: StatusResponseV1
    let started = now()
    do {
      fresh = try await Container.shared.apiClient(connection.endpoint(for: url)).status().shown
      guard asked == link else { return false }
      let sold = sayFinishedCloses(previous: status, fresh: fresh.status)
      RowMotion.show(fresh, over: response) { response = fresh }
      stopWatch.read(fresh.status)
      entryWatch.read(fresh.status, now: now(), commandMaxAge: keepSeconds)
      desk.read(fresh)
      reads.answered(seconds: now().timeIntervalSince(started))
      lastReadAt = now()
      followBotClock(servedAt: fresh.servedAt.date)
      resolveAwaited(fresh, sold: sold)
      pushRegistrar.reached(connection.endpoint(for: url))
    } catch {
      if asked == link { reads.failed(error, hadAnswer: lastReadAt != nil, at: now()) }
      // A too-old build still reached the bot, which takes its push tokens: alerts keep coming.
      if error as? APIError == .updateRequired { pushRegistrar.reached(connection.endpoint(for: url)) }
      return false
    }
    await settleLost(url)
    if response?.needsSettings(settings, readFor: settingsReadFor) ?? (settings == nil) { await refreshSettings(url) }
    // The jobs for the headline's countdown: read once per bot day, and again once the bot's day
    // edge it named has passed (it then names the next one).
    if jobsReadDay != today || jobs?.dayBoundary.map({ $0.at.date <= botNow }) == true {
      jobsReadDay = today
      await refreshJobs()
      if jobs == nil { jobsReadDay = nil }
    }
    return asked == link && !fresh.stale && fresh.status != nil
  }

  /// Takes the bot's clock from a status served at `servedAt` (`BotClock`: a stamp held up on its
  /// way never turns it back, except while the tour holds the day on one moment, when the clock
  /// stands with each stamp).
  private func followBotClock(servedAt: Date) {
    let standing = Container.shared.tour().running
    if botClock.follow(servedAt: servedAt, now: now(), source: link, standing: standing) {
      botClockOffset = botClock.offset
    }
  }

  /// Try now (board ConnState): reads /status at once, for at most `ReadFailures.tryLimitSeconds`.
  /// True when it answered. A read still on its way then is cancelled and counts as a try with no
  /// answer, so the sheet says so instead of spinning on; the poll goes on at its own pace.
  func tryNow() async -> Bool {
    let asked = link
    let before = lastReadAt
    let answered = await withTaskGroup(of: Bool?.self) { group in
      group.addTask { await self.readStatus() }
      group.addTask {
        try? await Task.sleep(for: .seconds(ReadFailures.tryLimitSeconds))
        return nil
      }
      let first = await group.next() ?? nil
      group.cancelAll()
      return first
    }
    guard let answered else {
      // The status answered and only the reads after it were still on their way: an answer.
      guard asked == link, lastReadAt == before else { return asked == link }
      reads.failed(.tryTimedOut, hadAnswer: lastReadAt != nil, at: now())
      return false
    }
    // Answered: the link is up even when the bot's status is stale (the words then say so).
    return answered || (asked == link && reads.inRow == 0 && response != nil)
  }

  /// The device's network came back (`onNetworkReturn`): a link that is down is tried at once,
  /// the socket included, rather than at its next scheduled try. Nothing while the link is fine
  /// or the bot asked to wait.
  func networkReturned() async {
    guard connectionMessage?.action == .tryNow else { return }
    await liveSocket?.refresh([LiveOwner.status])
    _ = await tryNow()
  }

  /// Pull to refresh: the status, and the settings read again, since the owner may have changed
  /// config/bot.toml and restarted the bot.
  func refreshAll() async {
    await refresh()
    guard let url = connection.url, fetchError == nil else { return }
    await refreshSettings(url)
  }

  /// Reads the bot's last broker read; the answer is dropped when the address changed meanwhile.
  func refreshAccount() async {
    guard let url = connection.url else { return }
    do {
      let read = try await Container.shared.apiClient(connection.endpoint(for: url)).account()
      guard connection.url == url else { return }
      account = read
      tradingRules.keep(read.account)
      accountError = nil
    } catch is CancellationError {
      return
    } catch {
      // After a refused read an old snapshot would read as the broker's state now; without a link the
      // screen says it is old.
      if connection.url == url, !ErrorText.keepsShown(account, after: error) {
        account = nil
        accountError = Self.describe(error) ?? accountError
      }
    }
  }

  /// Reads the bot's last broker read at the status poll rate until cancelled; used while a screen
  /// that shows it is open.
  func followAccount() async {
    if let socket = liveSocket {
      await socket.follow(LiveOwner.account, { [client] in [client.accountWatch] }, read: { [weak self] in
        await self?.refreshAccount()
      })
      return
    }
    while !Task.isCancelled {
      await refreshAccount()
      let seconds = response.map { NSDecimalNumber(decimal: $0.pollSeconds.value).doubleValue }
        ?? Self.initialPollSeconds
      try? await Task.sleep(for: .seconds(max(seconds, Self.minimumPollSeconds)))
    }
  }

  /// Reads the broker key's accounts; the answer is dropped when the address changed meanwhile.
  func refreshBrokerAccounts() async {
    guard let url = connection.url else { return }
    do {
      let read = try await Container.shared.apiClient(connection.endpoint(for: url)).brokerAccounts()
      guard connection.url == url else { return }
      brokerAccounts = read
      brokerAccountsError = nil
    } catch is CancellationError {
      return
    } catch {
      // An old list cannot say which account the bot trades now. A bot without the route (an
      // older bot, the demo day) has no card at all; any other failure is said on the card.
      if connection.url == url {
        brokerAccounts = nil
        brokerAccountsError = BrokerAccountCard.notServed(error) ? nil : Self.describe(error) ?? brokerAccountsError
      }
    }
  }

  /// Whether the broker's screen has something to show: the accounts, the keys, or why they could
  /// not be read.
  var showsBroker: Bool {
    brokerAccounts != nil || brokerAccountsError != nil || broker.document != nil || broker.error != nil
  }

  /// Reads the broker key's accounts whenever the bot writes them, until cancelled; used while
  /// Settings is on screen.
  func followBrokerAccounts() async {
    if let socket = liveSocket {
      await socket.follow(LiveOwner.brokerAccounts, { [client] in [client.brokerAccountsWatch] }, read: { [weak self] in
        await self?.refreshBrokerAccounts()
      })
      return
    }
    while !Task.isCancelled {
      await refreshBrokerAccounts()
      let seconds = response.map { NSDecimalNumber(decimal: $0.pollSeconds.value).doubleValue }
        ?? Self.initialPollSeconds
      try? await Task.sleep(for: .seconds(max(seconds, Self.minimumPollSeconds)))
    }
  }

  /// Reads the checks before live trading; a failed read clears them, so an old "ready" never
  /// reads as current.
  func refreshReadiness() async {
    guard let url = connection.url else { return }
    do {
      let read = try await Container.shared.apiClient(connection.endpoint(for: url)).readiness()
      guard connection.url == url else { return }
      readiness = read
      readinessError = nil
    } catch is CancellationError {
      return
    } catch {
      // A bot without the route (an older bot, the demo day) has no checks to show.
      if connection.url == url {
        readiness = nil
        readinessError = ReadinessCard.notServed(error) ? nil : Self.describe(error) ?? readinessError
      }
    }
  }

  /// What Settings' trading mode card shows and does about live trading; nil from a bot that cannot
  /// switch it.
  var liveControl: LiveControl? {
    guard let card = broker.card else { return nil }
    return LiveControl(card, live: broker.live, limit: settings?.risk.maxDailyLossUsd.value,
      open: status?.positions.count, now: botNow, device: SignInDevice.current.connectionDevice,
      confirm: { [weak self] in
        guard let self else { return false }
        return await broker.confirm(client: client, reason: LiveText.reason(broker.live.offer))
      }, turnOff: { [weak self] in
        guard let self else { return false }
        return await broker.turnOff(client: client)
      }, signInAgain: { await DeviceSignOut.run() })
  }

  /// Reads the broker keys and live trading until cancelled, while a screen shows them.
  func followBroker() async {
    guard connection.url != nil else { return }
    await broker.follow(client: client)
  }

  /// Reads the checks before live trading until cancelled, while Settings shows them: an answer is
  /// about today, so one read when Settings opened would soon be an old one.
  func followReadiness() async {
    while !Task.isCancelled {
      await refreshReadiness()
      try? await Task.sleep(for: .seconds(ReadinessCard.readSeconds))
    }
  }

  func refreshJobs() async {
    guard let url = connection.url else { return }
    do {
      let read = try await Container.shared.apiClient(connection.endpoint(for: url)).jobs()
      guard connection.url == url else { return }
      jobs = read
      jobsError = nil
    } catch is CancellationError {
      return
    } catch {
      if connection.url == url {
        jobs = nil
        jobsError = Self.describe(error) ?? jobsError
      }
    }
  }

  /// Reads the System card; a failed read clears it, so an old state never reads as current.
  func refreshSystem() async {
    guard let url = connection.url else { return }
    do {
      let read = try await Container.shared.apiClient(connection.endpoint(for: url)).system()
      guard connection.url == url else { return }
      system = read
      desk.read(read)
      systemError = nil
    } catch is CancellationError {
      return
    } catch {
      if connection.url == url {
        system = nil
        systemError = Self.describe(error) ?? systemError
      }
    }
  }

  /// Reads the notification settings.
  func refreshAlerts() async {
    guard let url = connection.url else { return }
    await alertRouting.refresh(Container.shared.apiClient(connection.endpoint(for: url)))
  }

  /// Turns one alert kind on or off on one channel (PUT /alerts/routing): sent once, the answer
  /// shown; a refusal is kept in `alertRouting.changeError`.
  func setAlertRoute(_ cell: AlertCell, on: Bool) async {
    guard let url = connection.url else { return }
    await alertRouting.set(cell, on: on, client: Container.shared.apiClient(connection.endpoint(for: url)))
  }

  /// Turns every cell of a group card on one channel on or off as one change (PUT
  /// /alerts/routing with an array): all or nothing.
  func setAlertRoutes(_ cells: [AlertCell], on: Bool) async {
    guard let url = connection.url else { return }
    await alertRouting.set(all: cells, on: on, client: Container.shared.apiClient(connection.endpoint(for: url)))
  }

  /// Reads the trading rules.
  func refreshTradingRules() async {
    guard let url = connection.url else { return }
    await tradingRules.refresh(Container.shared.apiClient(connection.endpoint(for: url)))
  }

  /// What the "Trading rules" screens ask for, each sent once to the bot; a looser rule asks for
  /// Face ID (or the passcode) first.
  var tradingRulesActions: TradingRulesActions {
    TradingRulesActions { [weak self] rule, value in
      guard let self, let url = connection.url else { return false }
      return await tradingRules.set(rule, to: value, client: Container.shared.apiClient(connection.endpoint(for: url)),
        confirm: Self.confirmLooserRule)
    } cancelWaiting: { [weak self] rule in
      guard let self, let url = connection.url else { return false }
      return await tradingRules.cancelWaiting(rule, client: Container.shared.apiClient(connection.endpoint(for: url)))
    } putBack: { [weak self] plan in
      guard let self, let url = connection.url else { return false }
      return await tradingRules.putBack(plan, client: Container.shared.apiClient(connection.endpoint(for: url)),
        confirm: Self.confirmLooserRule)
    }
  }

  private static func confirmLooserRule() async -> OwnerCheck {
    await Biometrics.confirm(String(localized: TradingRulesText.reason))
  }

  func refreshConfig() async {
    guard let url = connection.url else { return }
    do {
      let read = try await Container.shared.apiClient(connection.endpoint(for: url)).config()
      guard connection.url == url else { return }
      config = read
      configError = nil
    } catch {
      // A cancelled read keeps what was shown.
      if connection.url == url, let described = Self.describe(error) {
        config = nil
        configError = described
      }
    }
  }

  /// How many screens of Settings show: a pushed one comes before the one under it goes, so the
  /// count stays above zero until Settings is left.
  private(set) var settingsScreens = 0
  /// Settings or a screen pushed over it is in front, so what they show is read.
  var readsSettings: Bool { settingsScreens > 0 }

  /// A screen of Settings appeared, or went.
  func settingsScreen(shown: Bool) {
    settingsScreens = max(0, settingsScreens + (shown ? 1 : -1))
  }

  /// Everything Settings' screens show, read until cancelled. One reader for all of them: each
  /// owner of the live socket is followed once, so a screen that goes never ends the reads of the
  /// one that came.
  func followSettings() async {
    async let account: Void = followAccount()
    async let jobs: Void = followJobs()
    async let accounts: Void = followBrokerAccounts()
    async let readiness: Void = followReadiness()
    async let keys: Void = followBroker()
    await refreshConfig()
    _ = await (account, jobs, accounts, readiness, keys)
  }

  /// The bot's recorded days, newest first (GET /days); nil without a bot's address, where nothing is read.
  func recordedDays() async throws -> [DaySummary]? {
    guard connection.url != nil else { return nil }
    return try await client.days().days
  }

  /// Reads the jobs and the System card at the status poll rate until cancelled; used while
  /// Settings is open.
  func followJobs() async {
    if let socket = liveSocket {
      await socket.follow(LiveOwner.settings, { [client] in [client.jobsWatch, client.systemWatch] }, read: { [weak self] in
        await self?.refreshJobs()
        await self?.refreshSystem()
      })
      return
    }
    while !Task.isCancelled {
      await refreshJobs()
      await refreshSystem()
      let seconds = response.map { NSDecimalNumber(decimal: $0.pollSeconds.value).doubleValue }
        ?? Self.initialPollSeconds
      try? await Task.sleep(for: .seconds(max(seconds, Self.minimumPollSeconds)))
    }
  }

  /// Reads the System card until the followed start ends: it alone says that the checks before the
  /// start failed, as a bot that did not start writes no status.
  private func followStart() {
    startWatch?.cancel()
    startWatch = Task { [weak self] in
      if let socket = self?.liveSocket {
        await socket.follow(LiveOwner.start, { [weak self] in await self?.startWatches() ?? [] },
          read: { [weak self] in await self?.readStart() })
        return
      }
      while !Task.isCancelled, let self {
        await readStart()
        try? await Task.sleep(for: .seconds(pollSeconds))
      }
    }
  }

  private func startWatches() -> [LiveSocket.Watch] { [client.systemWatch] }

  /// One read for `followStart`, which ends once the start is no longer followed.
  private func readStart() async {
    if desk.followsStart { await refreshSystem() }
    if !desk.followsStart { startWatch?.cancel() }
  }

  /// Reads the shown day's flow, skipped signals, watched symbols, symbols and fast movers, all at
  /// once, and shows them together once every read has answered (what cannot
  /// show at once shows its loader, then all of it at once, never cards popping in one by one);
  /// the API keeps a past day's answers (api/settled.py), so they normally answer within
  /// milliseconds. The answers are dropped when the address or the shown day changed meanwhile,
  /// and a cancelled read changes nothing.
  func refreshFlow() async {
    guard let url = connection.url else { return }
    let day = shownDay
    let client = Container.shared.apiClient(connection.endpoint(for: url))
    async let flow = Self.outcome { try await client.flow(day: day) }
    async let skipped = Self.outcome { try await client.skipped(day: day) }
    async let watching = Self.outcome { try await client.watching(day: day) }
    async let symbols = Self.outcome { try await client.symbols(day: day) }
    async let movers = Self.outcome { try await client.movers(day: day) }
    let read = await (flow, skipped, watching, symbols, movers)
    guard stillShown(url, day), !Task.isCancelled else { return }
    showFlow(read.0, day: day)
    showSkipped(read.1, day: day)
    showWatching(read.2, day: day)
    showSymbols(read.3, day: day)
    showMovers(read.4, day: day)
  }

  /// One read's document, or why it failed; read off the main actor, shown on it.
  nonisolated static func outcome<Document: Sendable>(
    _ read: @Sendable () async throws -> Document
  ) async -> Result<Document, any Error> {
    do { return .success(try await read()) } catch { return .failure(error) }
  }

  /// Whether an answer read for `day` from `url` is still the one to show.
  private func stillShown(_ url: URL, _ day: WireDate) -> Bool { connection.url == url && day == shownDay }

  private func showFlow(_ read: Result<FlowV1, any Error>, day: WireDate) {
    switch read {
    case .success(let document):
      RowMotion.show(document, over: flow) { flow = document }
      flowRead.answered(at: now())
    case .failure(let error):
      // Counts this day's reads answered stay, dated by the funnel's strip; any others prove
      // nothing about the day now.
      if flow != nil, !flowRead.keeps(flow, of: day, after: error) {
        flow = nil
        flowRead = CardRead()
      }
      // The link's failure (the socket reconnecting as the app comes back) is no failure of the
      // funnel's: the header speaks for it.
      if !ErrorText.isLinkFailure(error) { flowRead.failed(Self.describe(error)) }
    }
    flowAnsweredDay = day
  }

  /// The refusals only place refused symbols on the board; without them they stay where they
  /// stopped, so a failed read is not an error of its own.
  private func showSkipped(_ read: Result<SkippedV1, any Error>, day: WireDate) {
    if case .failure(let error) = read, ErrorText.keepsShown(skipped, of: day, after: error) { return }
    let shown = try? read.get()
    RowMotion.show(shown, over: skipped) { skipped = shown }
  }

  /// The latest calculated size of the Risk room; a refused read leaves it unknown (nil), never empty.
  private func showWatching(_ read: Result<WatchingV1, any Error>, day: WireDate) {
    if case .failure(let error) = read, ErrorText.keepsShown(watching, of: day, after: error) { return }
    watching = try? read.get()
  }

  /// The shown day's symbols (the funnel's Quote and Bars, the Symbols screen).
  private func showSymbols(_ read: Result<SymbolsV1, any Error>, day: WireDate) {
    switch read {
    case .success(let document):
      symbols = document
      symbolsError = nil
    case .failure(let error) where ErrorText.keepsShown(symbols, of: day, after: error):
      break  // the link's, as for the funnel
    case .failure(let error):
      symbols = nil
      symbolsError = Self.describe(error) ?? symbolsError
    }
  }

  /// The shown day's fast movers (the Fast movers card), likewise.
  private func showMovers(_ read: Result<MoversV1, any Error>, day: WireDate) {
    switch read {
    case .success(let document):
      RowMotion.show(document, over: movers) { movers = document }
      moversRead.answered(at: now())
    case .failure(let error):
      if movers != nil, !moversRead.keeps(movers, of: day, after: error) {
        movers = nil
        moversRead = CardRead()
      }
      if !ErrorText.isLinkFailure(error) { moversRead.failed(Self.describe(error)) }
    }
  }

  /// Today's price line of `symbol` for the Symbols detail, against `previousClose`
  /// (`SymbolDayLine`: the bot's stored bars, a chart read only without them); nil unconnected.
  func symbolDayLine(_ symbol: String, previousClose: Decimal?) async -> SymbolDayLine? {
    guard let url = connection.url else { return nil }
    let client = Container.shared.apiClient(connection.endpoint(for: url))
    return await SymbolDayLine.read(symbol, day: symbols?.day ?? shownDay, today: today,
      previousClose: previousClose, client: client)
  }

  /// The first /flow answer for the shown day has not come yet (a new address, a new day).
  var flowPending: Bool { flowAnsweredDay != shownDay }

  /// Retry on the funnel's or the fast movers' strip (board CardStale): reads the shown day's
  /// flow again, at most `ReadFailures.tryLimitSeconds`. True when the card's read answered.
  func retry(_ card: CardStale.Card) async -> Bool {
    let finished = await ManualRead.limited { await self.refreshFlow() }
    guard finished else { return false }
    return switch card {
    case .funnel: flowRead.failure == nil
    case .movers: moversRead.failure == nil
    // Watching closely reads on its own (`WatchingModel.retry`).
    case .model: false
    }
  }

  /// The funnel's strip, or nil while its reads answer.
  var flowStale: CardStale? { flowRead.stale(.funnel, hasData: flow != nil) }
  /// The Fast movers card's strip, likewise.
  var moversStale: CardStale? { moversRead.stale(.movers, hasData: movers != nil) }

  /// Names of the model's followers on the live socket, one per group of reads.
  enum LiveOwner {
    /// The status and everything that follows it.
    static let status = "ios.status"
    /// The live quotes.
    static let quotes = "ios.quotes"
    /// The broker account while a screen shows it.
    static let account = "ios.account"
    /// The broker key's accounts while Settings is open.
    static let brokerAccounts = "ios.brokerAccounts"
    /// The jobs and the System card while Settings is open.
    static let settings = "ios.settings"
    /// The System card while a start is followed.
    static let start = "ios.start"
    /// The shown day's cards while Home is on screen.
    static let flow = "ios.flow"
  }

  /// The client of the shown address (a demo day's or a signed-out one reads no socket).
  private var client: APIClient {
    Container.shared.apiClient(connection.url.map { connection.endpoint(for: $0) } ?? APIClient.Endpoint(baseURL: BotAddress.url))
  }

  /// What the account's devices are read and signed out with.
  var devicesClient: APIClient { client }

  /// The live socket the shown address is read over, when it is (signed in with the bot).
  private var liveSocket: LiveSocket? { connection.url == nil ? nil : client.liveSocket }

  /// The shown day's cards.
  private func flowWatches() -> [LiveSocket.Watch] {
    let client = client
    return [client.flowWatch(day: shownDay), client.skippedWatch(day: shownDay), client.watchingWatch(day: shownDay),
      client.symbolsWatch(day: shownDay), client.moversWatch(day: shownDay)]
  }

  /// Pull to refresh on a screen that shows what `owners` follow: the bot sends those documents
  /// again, or a socket that is down connects now; nothing on the demo day.
  func pull(_ owners: String...) async {
    await liveSocket?.refresh(owners)
  }

  /// Reads the shown day's flow until cancelled, every `flowSeconds` while the bot trades today,
  /// else every `restSeconds`; used while Home is on screen. A new shown day restarts it.
  func followFlow() async {
    if let socket = liveSocket {
      await socket.follow(LiveOwner.flow, { [weak self] in await self?.flowWatches() ?? [] }, read: { [weak self] in
        await self?.refreshFlow()
      })
      return
    }
    var readAt: Date?
    while !Task.isCancelled {
      // Calm: read once per `restSeconds`, but look every `flowSeconds`, so the session's start
      // is followed at once.
      let calm = !isLive || restsBySchedule
      if !calm || readAt.map({ Date.now.timeIntervalSince($0) >= Self.restSeconds }) ?? true {
        readAt = Date.now
        await refreshFlow()
      }
      try? await Task.sleep(for: .seconds(Self.flowSeconds))
    }
  }

  /// Reads the bot's configuration; the answer is dropped when the address changed meanwhile.
  private func refreshSettings(_ url: URL) async {
    let startedAt = response?.apiStartedAt
    do {
      let read = try await Container.shared.apiClient(connection.endpoint(for: url)).settings()
      guard connection.url == url else { return }
      settings = read
      settingsReadFor = startedAt
      settingsError = nil
    } catch {
      if connection.url == url { settingsError = Self.describe(error) ?? settingsError }
    }
  }

  /// Queues a command once. Refused unless the status is fresh when tapped; `confirmOwner`
  /// (Face ID or passcode) runs first when given. Right before the send the status is read again
  /// from the bot (not the last poll), and the command is refused unless that very read answered,
  /// from the same address, with a current status (backlog A4): a bot that went stale during the
  /// dialog or Face ID, or a read that failed, never gets the command. The send carries one
  /// idempotency key per decision; a lost answer keeps it, says the outcome is unknown and is
  /// settled by the API's receipt, never by a send under a new key (backlog A3).
  func send(_ command: OperatorCommand, confirmOwner: (() async -> OwnerCheck)? = nil) async {
    let title = Board.commandTitle(for: command)
    let press = CommandPress.command(command)
    desk.pressed(press)
    guard !sending else { return failed(press, L10n.Notice.busy(title)) }
    guard canCommand, let url = connection.url else { return failed(press, L10n.Notice.notCurrent(title)) }
    // One send of a command at a time across both iPad layouts' models (`CommandKeyStore`).
    guard keyStore.begin(command) else { return failed(press, L10n.Notice.busy(title)) }
    let asked = link
    sending = true
    inFlight = command
    // A new command: an earlier close-and-stop's refusal is no longer the news.
    stopWatch.forget()
    defer {
      sending = false
      inFlight = nil
      keyStore.end(command)
    }
    if let confirmOwner {
      desk.asking = press
      let answer = await confirmOwner()
      desk.asking = nil
      switch answer {
      case .confirmed: break
      case .declined: return failed(press, L10n.Notice.ownerDeclined(title))
      case .unavailable(let cause):
        failed(press, L10n.Notice.notConfirmed(title, cause))
        return
      }
    }
    guard asked == link, await readStatus(), asked == link, connection.url == url else {
      if asked == link, readFailure?.cause == .offline { return failedOffline(command, title) }
      return failed(press, L10n.Notice.wentStale(title))
    }
    // Face ID was decided by the status shown at the press; when the read just made says the bot
    // now trades live and this command needs the owner there, the owner was never asked for it.
    guard !BotControl.unasked(command, asked: confirmOwner != nil, live: tradesLive) else {
      return failed(press, L10n.Notice.becameLive(title))
    }
    let key = keys.key(for: command, now: now(), settings: settings)
    let sentAt = now()
    let outcome = await CommandSend.send(command, key: key,
      client: Container.shared.apiClient(connection.endpoint(for: url)))
    guard asked == link else { return }
    switch outcome {
    case .queued(let accepted):
      keys.settled(command)
      queued(accepted, command: command, title: title)
    case .refused(let cause):
      keys.settled(command)
      failed(press, L10n.Notice.failed(title, cause))
    case .neverLeft:
      reads.lostSend()
      failedOffline(command, title)
    case .unknown:
      keys.lost(command, key: key, at: sentAt)
      reads.lostSend()
      failed(press, CommandCardText.checkingSend, named: title)
    }
    await refresh()
  }

  /// A press that was not carried out, or whose outcome is not known: said under its card, and in
  /// a notice when no screen shows that card, with the command's title where `text` lacks it (`named`).
  private func failed(_ press: CommandPress, _ text: LocalizedStringResource, named title: String? = nil) {
    desk.failed(press, String(localized: text))
    if !desk.shows(press) { notice = Notice(title.map { CommandCardText.named($0, text) } ?? text, tone: .failure) }
  }

  /// `command` pressed without a network on this device.
  private func failedOffline(_ command: OperatorCommand, _ title: String) {
    failed(.command(command), keys.offlineLine(command, on: SignInDevice.current.connectionDevice), named: title)
  }

  /// A queued command: awaited in recent_commands and followed on its card; said in a notice when
  /// no screen shows that card. `shown` as in `CommandDesk.queued`.
  private func queued(
    _ accepted: CommandAcceptedV1, command: OperatorCommand, title: String, shown: StatusResponseV1? = nil
  ) {
    desk.awaits(accepted.command.commandId, command, title: title)
    let answered = desk.queued(command, accepted.command, maxAge: keepSeconds, shown: shown)
    entryWatch.queued(accepted.command)
    if answered, let shown { return resolveAwaited(shown) }
    if let warning = accepted.warning {
      notice = Notice(L10n.Notice.queuedWarning(title, warning), tone: .failure)
    } else if !desk.shows(.command(command)) {
      notice = Notice(L10n.Notice.queued(title), tone: .info)
    }
  }

  /// How long a lost send's key is kept: the bot's command age limit, nil while it is not known.
  private var keepSeconds: Decimal? { settings?.commandMaxAgeSeconds?.value }

  /// Reads the receipt of every send whose answer was lost, after a good status read at `url`:
  /// queued goes on as any queued command, not queued is said so and its key dropped; a receipt
  /// that cannot be read leaves it unknown until the next read. A key past the bot's command age,
  /// or one whose receipt the API cannot serve, is dropped with a notice to check the status
  /// before sending again. Not while a send is under way, which settles its own command.
  private func settleLost(_ url: URL) async {
    guard !sending, keyStore.sending.isEmpty else { return }
    for command in keys.expire(now: now(), settings: settings) {
      failed(.command(command), L10n.Notice.outcomeNotKnown(Board.commandTitle(for: command)))
    }
    let asked = link
    for (command, kept) in keys.unknown {
      let outcome = await CommandSend.receipt(key: kept.key,
        client: Container.shared.apiClient(connection.endpoint(for: url)))
      guard asked == link, keys.unknown[command] == kept else { return }
      let title = Board.commandTitle(for: command)
      switch outcome {
      case .queued(let accepted):
        keys.settled(command)
        queued(accepted, command: command, title: title, shown: response)
      case .notQueued:
        keys.settled(command)
        failed(.command(command), L10n.Notice.notQueued(title))
      case .unserved:
        keys.settled(command)
        failed(.command(command), L10n.Notice.outcomeNotKnown(title))
      case .unknown:
        continue
      }
    }
  }

  /// Start makes sense when the Mac answers and no current status says the bot is alive (a stale
  /// or missing status proves nothing; the API checks again and launchd never restarts a running job).
  var canStartBot: Bool {
    guard isConfigured, !linkLost, response != nil, !botStarting, !sending else { return false }
    guard desk.phase(.start, sending: false) == .ready else { return false }
    guard let status, response?.stale == false else { return true }
    return status.botState == .stopped
  }

  /// Asks the API to start the bot job on its host (POST /commands/start-bot), once, after the
  /// owner's Face ID when `confirmOwner` is given (live trading, `BotControl.needsOwnerToStart`): Start
  /// clears an operator stop and lets the bot trade again.
  func startBot(confirmOwner: (() async -> OwnerCheck)? = nil) async {
    let title = String(localized: L10n.Control.startBot)
    desk.pressed(.start)
    guard canStartBot, let url = connection.url else { return failed(.start, L10n.Notice.notCurrent(title)) }
    botStarting = true
    defer { botStarting = false }
    stopWatch.forget()
    if let confirmOwner {
      desk.asking = .start
      let answer = await confirmOwner()
      desk.asking = nil
      switch answer {
      case .confirmed: break
      case .declined: return failed(.start, L10n.Notice.ownerDeclined(title))
      case .unavailable(let cause):
        failed(.start, L10n.Notice.notConfirmed(title, cause))
        return
      }
    }
    guard connection.url == url else { return }
    // A status read during Face ID can turn paper into live: Start then needs the owner too.
    guard !BotControl.unasked(nil, asked: confirmOwner != nil, live: tradesLive) else {
      return failed(.start, L10n.Notice.becameLive(title))
    }
    do {
      let answer = try await Container.shared.apiClient(connection.endpoint(for: url)).startBot()
      guard connection.url == url else { return }
      desk.started(answer, maxAge: keepSeconds)
      followStart()
      if !desk.shows(.start) {
        notice = Notice(answer.stopMarkerCleared ? L10n.Notice.startRequestedCleared : L10n.Notice.startRequested,
          tone: .info)
      }
    } catch {
      let outcome = CommandSend.outcome(of: error)
      if outcome.lostTheLink { reads.lostSend() }
      if outcome == .neverLeft {
        failed(.start, CommandCardText.notSentOffline(SignInDevice.current.connectionDevice), named: title)
      } else {
        // Start has no key and no receipt to find out by whether it arrived.
        failed(.start, CommandSend.startMayHaveArrived(error)
          ? L10n.Notice.outcomeNotKnown(title) : L10n.Notice.failed(title, ErrorText.text(error)))
      }
    }
    await refresh()
  }

  /// Where a command's action card stands: loading from the press until the bot's own answer,
  /// done for a moment once the bot carried it out, ready otherwise.
  func phase(_ command: OperatorCommand) -> ActionCard.Phase {
    desk.phase(.command(command), sending: inFlight == command)
  }

  /// Start the bot's card and Stop's, as `phase(_:)`, with what each says while on its way.
  var startCard: (phase: ActionCard.Phase, line: LocalizedStringResource) { desk.start(sending: botStarting, response) }
  var stopCard: (press: CommandPress, phase: ActionCard.Phase, line: LocalizedStringResource) {
    desk.stop(sending: inFlight, response)
  }

  /// Which of the bot's cards bot control and Settings show.
  var botCards: CommandDesk.Cards {
    desk.cards(response, sending: inFlight, starting: botStarting, canStart: canStartBot)
  }

  /// The close card of the position `symbol` on screen.
  func closeCard(_ symbol: String) -> CommandDesk.CloseCard { desk.close(of: symbol, sending: inFlight, response) }
  /// Close all has something of its own to sell (`CommandDesk.closeAllStands`).
  var closeAllStands: Bool {
    let status = response?.status
    let sold = status?.positions.first.map(\.symbol).map { symbol in
      status?.close(of: symbol) == nil && status?.mismatch(of: symbol)?.brokerHoldsNone == true
    }
    return desk.closeAllStands(sending: inFlight, response, soldElsewhere: sold == true)
  }
  /// Every open position is already being closed (`CommandDesk.closeAllRests`).
  var closeAllRests: Bool { desk.closeAllRests(sending: inFlight, response) }
  var closeAllRest: CommandRest? { desk.closeAllRest(sending: inFlight, response) }

  /// The bot trades real money: its status names Production, or an environment the app does not
  /// know, or there is no status to say (never taken for paper).
  var tradesLive: Bool {
    guard let name = status?.environment, let environment = BotEnvironment(rawValue: name) else { return true }
    return environment == .production
  }

  /// Signs this phone out (`DeviceSignOut`); the screens turn to the sign-in.
  func signOut() async {
    await DeviceSignOut.run()
  }

  /// A close that sold everything takes its position off the list; the notice says what it sold
  /// at and made, once, and names every sale of closes that worked together. Returns their symbols.
  private func sayFinishedCloses(previous: StatusV1?, fresh: StatusV1?) -> Set<String> {
    let trades = soldTogether.read(previous: previous, fresh: fresh)
    if let words = SoldWords(trades, pastDay: !isLive) {
      notice = Notice(words.title, detail: words.detail, tone: .success)
    }
    return Set(trades.map(\.symbol))
  }

  private func resolveAwaited(_ fresh: StatusResponseV1, sold: Set<String> = []) {
    for (title, record) in desk.outcomes(in: fresh.status, sold: sold) {
      switch record.outcome {
      case .done: notice = Notice(L10n.Notice.done(title), tone: .success)
      case .refused:
        let cause = record.causeText ?? String(localized: L10n.Notice.noCause)
        notice = Notice(L10n.Notice.refused(title, cause), tone: .failure)
      }
    }
  }

  /// Nil for a cancelled read: callers keep the error they had (`describe(error) ?? old`), so a read
  /// cancelled by `stop()` never clears a real failure and makes stale data look current.
  static func describe(_ error: Error) -> String? {
    ErrorText.describe(error)
  }
}
