import Foundation
import Observation
import TickrDesign
import TickrKit

/// Refresh pacing of the app. The status poll follows the server's `poll_seconds`; the rest are
/// app-side choices, kept together here.
enum Pace {
  /// Status poll before the first answer says the server's poll_seconds.
  static let initialPollSeconds: Double = 3
  /// Day list and today's day document (trades change at most a few times a day).
  static let historySeconds: Double = 30
  /// Bars of the open positions (one new M1 bar a minute).
  static let barsSeconds: Double = 15
  /// Candles of a range beyond one day (GET /chart): the bot keeps them a while, and the
  /// shortest candle there is five minutes long.
  static let chartSeconds: Double = 60
  /// The day's flow (screener chips, stage counts, stops, reconciliation) and the symbols the
  /// strategy is watching closely; both change with every decision.
  static let flowSeconds: Double = 5
  /// The day's cards and the quotes while nothing moves them: a recorded past day (its answers
  /// are settled), or the bot resting by its schedule.
  static let restSeconds: Double = 60
  /// The broker account read the bot keeps (GET /account); the API serves the bot's last read.
  static let accountSeconds: Double = 15
  /// The Lab's replay (GET /lab/replay) while the Lab is open: idle or done, and while it runs.
  static let labReplaySeconds: Double = 30
  static let labReplayRunningSeconds: Double = 3
}

/// A command the operator sent, followed until the bot reports its outcome.
public struct SentCommand: Identifiable, Equatable, Sendable {
  public let id: String
  public let kind: CommandKind
  public let title: String
  public var outcome: CommandOutcome?
  public var cause: String?
  public var warning: String?
  /// The send's answer was lost: whether it was queued is not known yet (`AppModel.settleLost`).
  public var unknown = false
}

/// A close that sold everything, said once (`AppModel.soldNotice`).
public struct SoldNotice: Identifiable, Equatable, Sendable {
  public let id = UUID()
  public let text: String
  /// What each sale made, when it names several.
  public let detail: String?
}

/// One open position as the app shows it, one row per position in the bot's status.
/// A position's own facts that its OPEN tag pulses for (`PositionRow.event`).
public struct PositionEvent: Hashable, Sendable {
  let quantity: DecimalString
  let stop: StopState
  let stopPrice: DecimalString?
}

public struct PositionRow: Identifiable, Equatable, Sendable {
  public let position: Position
  /// Close of the latest captured M1 bar, with its start time; nil until bars arrive.
  public let lastBarClose: Decimal?
  public let lastBarAt: Date?
  /// The entry price, then the closes since the entry, for the small chart: it starts at the fill,
  /// so the first bar after the entry already draws a line.
  public let closes: [Decimal]
  /// When each of `closes` was: the fill, then the end of each bar since it.
  public var closeTimes: [Date] = []
  /// Close of the newest captured bar however old it is; shown as history when it is not fresh.
  public var latestClose: Decimal?
  /// The live bid of the bot's quotes (`LivePrice`); nil without one, and then the price is the
  /// fresh bar's close.
  public var live: LivePrice?

  /// The position's current price: the live bid, else the close of a fresh captured bar.
  public var price: Decimal? { live?.bid ?? lastBarClose }
  /// The small chart's line: the closes, ending at the live bid when there is one.
  public var line: [Decimal] { closes + (live.map { [$0.bid] } ?? []) }
  /// The same line with its times, for the card's wide chart; empty without them.
  public var points: [PositionPriceChart.Point] {
    guard closeTimes.count == closes.count else { return [] }
    let bars = zip(closeTimes, closes).map { PositionPriceChart.Point(at: $0, price: $1) }
    return bars + (live.map { [PositionPriceChart.Point(at: $0.quotedAt, price: $0.bid)] } ?? [])
  }

  public var id: String { position.symbol }
  public var entry: Decimal { position.entryPrice.value }
  public var stop: Decimal? { position.stop.price?.value }
  public var quantity: Decimal { position.quantity.value }

  public var unrealized: Decimal? { price.map { ($0 - entry) * quantity } }
  /// Result at the newest captured bar, fresh or not.
  public var latestUnrealized: Decimal? { latestClose.map { ($0 - entry) * quantity } }
  /// The newest bar is too old to be the current price: figures are shown greyed, as of its time.
  public var isStale: Bool { price == nil && latestClose != nil }
  /// What the bot did to the position, as its OPEN tag's dot marks it: a fill (the quantity), a
  /// stop placed, verified or moved. A change is one pulse; a newer price is not an event.
  public var event: PositionEvent {
    PositionEvent(quantity: position.quantity, stop: position.stop.state, stopPrice: position.stop.price)
  }

  public var resultR: Decimal? {
    guard let last = price else { return nil }
    return Risk.multiple(entry: entry, stop: stop, price: last)
  }
  /// R at the newest captured bar, fresh or not.
  public var latestResultR: Decimal? {
    guard let last = latestClose else { return nil }
    return Risk.multiple(entry: entry, stop: stop, price: last)
  }
}

/// Everything the windows and the menu bar show. Polls the local API; never talks to the broker.
@MainActor
@Observable
public final class AppModel {
  // Connection.
  /// The bot's own API address (Settings › Status and control). The demo day never replaces it: switched
  /// off, the app is back on this very address.
  public private(set) var address: URL
  /// The "Demo day" switch (Settings › Look and menu bar): the app shows the demo day it carries (TickrKit
  /// `DemoDay`, played from its recording, never the network), and no other day.
  public private(set) var demoSwitch: Bool
  /// The first-run tour runs: the app shows the same demo day until it ends, whatever the switch
  /// says. Never saved: every launch starts on the bot's own data.
  public private(set) var touring = false
  /// The app shows the demo day: the switch is on, the tour runs, or the address given is the
  /// demo day's own (the iPad, whose connection turns to `DemoDay.address` for its switch and its
  /// tour and hands these screens that address, `connect(to:)`).
  public var demoDay: Bool { demoSwitch || touring || DemoDay.isDemo(address) }
  /// The address the app talks to: `address`, or the demo day's (`DemoDay.address`).
  public var baseURL: URL { DemoDay.address(address, demo: demoDay) }
  /// A fixed token for the bot: the iPad Simulator's own (`pair-simulator`); nil otherwise, a
  /// signed-in device's tokens being `BotSession`'s (`signedIn`).
  public private(set) var token: String?
  /// Whether this device is signed in with the bot (`SignInState`): its requests to the bot's
  /// address carry the access token `BotSession` keeps (never in the demo day).
  public private(set) var signedIn: Bool
  /// Proves the owner is the one pressing before a command is sent, `nil` for starting the bot,
  /// with the command's title as the reason; false refuses the command and sends nothing. It asks
  /// only where `needsOwner` says so (`protect`).
  @ObservationIgnored public var ownerCheck: (@MainActor (OperatorCommand?, String) async -> Bool)?
  /// The check asked after a card's hold where `needsOwner` says so ("Touch ID"), named on the
  /// card; nil until one is set.
  @ObservationIgnored public var ownerName: String?
  /// The same check before a looser trading rule, with why it could not be asked: Touch ID or the
  /// password on the Mac, Face ID or the passcode on the iPad.
  @ObservationIgnored public var rulesOwner = RulesOwner.unset
  /// The bot's own endpoint while the tour shows the demo day (`TourWatch`); nil when the
  /// "Demo day" switch is on, and the app shows no bot, and while nobody is signed in at the bot's own
  /// address, where nothing may be asked.
  public var botEndpoint: APIClient.Endpoint? {
    guard !demoSwitch else { return nil }
    let bot = APIClient.Endpoint(baseURL: address, token: token, signedIn: signedIn && address == BotAddress.url)
    return bot.waitsForSignIn ? nil : bot
  }
  /// Where every read and command of the screens goes: the address with its token.
  public var endpoint: APIClient.Endpoint {
    APIClient.Endpoint(baseURL: baseURL, token: token, signedIn: signedIn && !demoDay && address == BotAddress.url)
  }
  @ObservationIgnored private(set) var client: APIClient
  /// What the account's devices are read and signed out with.
  var devicesClient: APIClient { client }
  /// The current moment (Container.now; tests pin it).
  @ObservationIgnored @Injected(\.now) private var now
  /// The bot's live quotes (GET /quotes), read every `settings.quotes_poll_seconds`: every live
  /// price the app shows comes from here.
  @ObservationIgnored @Injected(\.liveQuotes) public var quotes
  /// Sends this Mac's push token to the bot once a status read there has answered.
  @ObservationIgnored @Injected(\.pushRegistrar) private var pushRegistrar
  /// How far the bot's clock is ahead of this Mac's, from the last status's `served_at`. The
  /// bot's clock decides what "today" is and how old its reads are: the Mac's clock can drift,
  /// and `tickr demo` plays a past day on a clock of its own.
  public private(set) var botClockOffset: TimeInterval = 0
  /// The bot's stamps behind `botClockOffset`.
  @ObservationIgnored private var botClock = BotClock()

  // Live state.
  public private(set) var response: StatusResponseV1? {
    didSet { handSale.follow(response?.status) }
  }
  /// The positions whose "Did you sell it by hand?" was answered "I did not sell it".
  public var handSale = HandSaleAnswers()
  /// The /status reads that failed in a row since the last answer (`ReadFailures`).
  public private(set) var reads = ReadFailures()
  /// Why /status can't be read, once that is more than one passing failure; nil after an answer.
  public var readFailure: ReadFailure? { reads.shown }
  /// When /status last answered, on this Mac's clock; nil until it answers at this address.
  public private(set) var lastReadAt: Date?
  /// When the poll reads /status next (this Mac's clock): the connection card counts down to it.
  public private(set) var nextReadAt: Date?
  /// The last failure's technical text (Settings); screens say `connectionState` instead.
  public var fetchError: String? { readFailure?.detail }
  public private(set) var settings: SettingsV1?
  public private(set) var settingsError: String?
  /// The API start (`StatusResponseV1.apiStartedAt`) the settings were read after: a new one reads them again.
  @ObservationIgnored private var settingsReadFor: WireTime?
  /// The broker's view of the account at the bot's last read; nil until read.
  public private(set) var account: AccountResponseV1?
  public private(set) var accountError: String?
  /// The broker key's accounts and the one the bot trades (GET /broker-accounts), read while
  /// Settings is open.
  public private(set) var brokerAccounts: BrokerAccountsV1?
  public private(set) var brokerAccountsError: String?
  /// The checks before live trading (GET /readiness), read while Settings is on screen.
  public private(set) var readiness: ReadinessV1?
  /// Why the checks could not be read, if they could not.
  public private(set) var readinessError: String?
  /// The broker keys and live trading (GET /broker), read while Settings shows them.
  public let broker = BrokerDesk()
  /// The Settings tab a press elsewhere asked the Settings window to show (the headline's "Choose
  /// one in Settings ›" asks for General, where the broker account card is); nil once shown.
  var settingsTabRequest: SettingsTab?
  /// The Lab's simulated replay of the active strategy (GET /lab/replay), read while the Lab is open.
  public private(set) var labReplay: LabReplayV1?
  /// Why it could not be read, if it could not.
  public private(set) var labReplayError: String?
  /// Why the last start was refused (409): a reason to wait, not a failure.
  public private(set) var labReplayRefusal: String?
  /// The replay as read when the refusal came, as state and run, and when it came: a later read
  /// that differs means the replay moved on, and past `Pace.labReplaySeconds` the reason may no
  /// longer hold (the session closed), so either clears it.
  private var labReplayRefusedAt: (state: LabReplayState?, runId: String?, at: Date)?
  /// A start is on its way to the API.
  public private(set) var labReplayStarting = false
  /// What runs on its own on the Mac (GET /jobs), read while Settings is open.
  public private(set) var jobs: JobsV1?
  /// Why the jobs could not be read, if they could not.
  public private(set) var jobsError: String?
  /// The System card (GET /system), read with the jobs while Settings is open.
  public private(set) var system: SystemV1?
  /// Why the System card could not be read, if it could not.
  public private(set) var systemError: String?
  /// The notification settings (GET /alerts) and the owner's changes on their way, read when
  /// Settings › Notifications opens.
  public let alertRouting = AlertRouting()
  /// The bot's trading rules and the owner's change on its way (Settings › Trading).
  public let tradingRules = TradingRulesStore()
  /// The bot day whose jobs were read for the headline's countdown (today's session); nil until
  /// they are, so a failed read is tried again at the next status.
  private var jobsReadDay: WireDate?
  /// The bot's configuration file as on disk (GET /config), read while Settings is open.
  public private(set) var config: ConfigV1?
  /// Why it could not be read, if it could not.
  public private(set) var configError: String?
  /// A start of the bot job is on its way to the API.
  public private(set) var botStarting = false

  // Navigation (the sidebar selection lives here so any card can jump to a section).
  var section: AppSection = .overview {
    // The Symbols screen belongs to the Overview: another section closes it, and the journal
    // line a ticker click marked is no longer marked.
    didSet {
      if section != .overview {
        symbolsTab = nil
        clearJournalFocus()
      }
      if section != .lab { refusalsReveal = false }
      // A section only today has opens today: the iPad's other layout may bring one back on a recorded day.
      if !AppSection.shown(live: isLive).contains(section) { selectedDay = nil }
    }
  }
  /// Whether the Lab was opened at its count of refused entries and has not yet brought it into view.
  var refusalsReveal = false
  /// The event a click on the event strip opened the Overview's journal at, its line marked.
  var journalFocus: Board.Event?
  /// Whether the click's request to bring that line into view (or open the journal's sheet on it)
  /// is not yet met: met once, so returning to the Overview does not scroll or open it again.
  var journalReveal = false

  /// The journal line is no longer marked: the Overview was left, or a screen over it opened.
  func clearJournalFocus() {
    journalFocus = nil
    journalReveal = false
  }
  /// The Symbols screen's tab while it is open over the Overview (a funnel stage or "Show all"
  /// of the fast movers opened it); nil shows the Overview itself.
  /// Kept by `OpenPlaces`, so a fold of the Duo keeps it open.
  var symbolsTab: SymbolsTab? {
    get { places.symbolsTab }
    set {
      places.symbolsTab = newValue
      // The Symbols screen over the Overview ends the mark of a clicked journal line.
      if newValue != nil { clearJournalFocus() }
    }
  }
  /// Whether this launch's opening animation (BrandOpening) has played: once per launch, not on
  /// reopening the window.
  var openingPlayed = false
  /// Whether the opening's mark has left for the header: the screen shows under it from then on,
  /// so Overview's cards rise as it flies, as the design times them.
  var openingFlying = false
  /// Centre of Overview's header mark on screen (global coordinates), where the opening lands.
  /// Observed, so the opening follows the mark while the header settles; only the opening reads it.
  var overviewMarkCentre: CGPoint?

  // History.
  public private(set) var days: [DaySummary] = []
  /// Whether the day list was read since the app points at this address: until then an empty list
  /// says nothing about the bot's record.
  public private(set) var daysRead = false
  public private(set) var historyError: String?
  /// nil = today (live). Otherwise a recorded day from `days`. With the demo day on, always nil:
  /// the demo day is the demo API's today, and no other day can be picked.
  public var selectedDay: WireDate? {
    didSet {
      if selectedDay != DemoDay.day(selectedDay, demo: demoDay) {
        selectedDay = nil
        return
      }
      if oldValue == nil, selectedDay != nil { todayParts = (today, shownParts) }
      if oldValue != selectedDay { beginDayLoad() }
      if !AppSection.shown(live: isLive).contains(section) { section = .overview }
      withdrawIfCommandsOff()
    }
  }
  /// The picked past day's trades (GET /days/<date>); nil while it is read, after a failed read
  /// and while today is shown. Never another day's document: it is cleared the moment another
  /// day is picked.
  public private(set) var dayDocument: DayV1?
  /// Why the picked past day's trades could not be read, if they could not (its own cause, not
  /// the day list's `historyError`).
  public private(set) var dayError: String?
  /// The read of the picked day that is under way; a newer pick cancels it.
  @ObservationIgnored private var dayLoad: Task<Void, Never>?
  /// The day whose cards `readDayCards` is reading together; nil when none is. The periodic
  /// reads leave that day's cards alone meanwhile.
  @ObservationIgnored private var cardsDay: WireDate?
  /// Number of the newest `readDayCards`; only it lifts `cardsDay` when it ends.
  @ObservationIgnored private var cardsRead = 0
  /// When the periodic flow read last ran (`start`), which reads calmly on a past day or while
  /// the bot rests.
  @ObservationIgnored private var flowReadAt: Date?
  /// What was read of the past days shown last: a day picked again shows at once, then is read
  /// again behind it (`PastDays`).
  @ObservationIgnored private var pastDays = PastDays<DayParts>()
  /// Today's parts as last shown before a past day was picked: back on today they show at once
  /// and are read again behind it, instead of empty cards refilling.
  /// Only for the New York date they were read on.
  @ObservationIgnored private var todayParts: (day: WireDate, parts: DayParts)?
  public private(set) var todayDocument: DayV1?
  /// The active strategy's ENTERs on the shown day that did not become a position; nil until read.
  /// The shown day's journal (GET /events); nil until read and when the bot cannot serve it (an
  /// older bot: today's card then shows what the status says).
  public private(set) var events: DayEventsV1?
  public private(set) var skipped: SkippedV1?
  public private(set) var skippedError: String?
  /// Gross performance in R over the `performanceDays` days that end on the shown day.
  public private(set) var performance: PerformanceV1?
  public private(set) var performanceError: String?
  /// The shown day's flow and watched symbols (GET /flow, GET /watching).
  public private(set) var flow: FlowV1?
  public var flowError: String? { flowRead.failure }
  public private(set) var watching: WatchingV1?
  public var watchingError: String? { watchingRead.failure }
  /// The shown day's symbols by the stage they got to, and its fast movers (GET /symbols,
  /// GET /movers): the funnel's counts, the Symbols screen and the Fast movers card.
  public private(set) var symbols: SymbolsV1?
  public private(set) var symbolsError: String?
  public private(set) var movers: MoversV1?
  public var moversError: String? { moversRead.failure }
  /// When the funnel, the watched symbols and the fast movers were read, whether each one's latest
  /// read failed and when the next is due (their cards' strips, board CardStale).
  public private(set) var flowRead = CardRead()
  public private(set) var watchingRead = CardRead()
  public private(set) var moversRead = CardRead()

  // Positions with their latest bars, from where the Chart reads them too (`DayBars`).
  private var barsBySymbol: [String: DayBars] = [:]
  /// The open positions (symbols, on `barsDay`) the last bars read was for. A status that lists
  /// others has their bars read at once (`refreshStatus`), not at the next bars poll.
  private var barsReadFor: [String] = []
  private var barsDay: WireDate?

  // Commands.
  public private(set) var sending = false
  /// The command being sent, while it is: its button shows the spinner (`.inFlight`).
  public private(set) var inFlight: OperatorCommand?
  /// The sent commands followed to the bot's own answer, for their cards (`CommandDesk`).
  @ObservationIgnored @Injected(\.commandDesk) var desk
  /// Reads the System card while a start is followed (`followStart`).
  @ObservationIgnored private var startWatch: Task<Void, Never>?
  public private(set) var sent: [SentCommand] = []
  public private(set) var toast: SentCommand?
  /// What a close that sold everything sold at and made ("ABCD sold at 12.55 · +$2.10"), shown
  /// for `Tokens.Hold.noticeSeconds` once its position left the list.
  public private(set) var soldNotice: SoldNotice?
  /// The sales `soldNotice` names together.
  @ObservationIgnored private var soldTogether = SoldTogether()
  /// When the toasts leave.
  @ObservationIgnored let toastTimers = ToastTimers()
  /// The bot command waiting for the operator's yes, and where it was asked (`BotControls`).
  /// Held here, not in the view that asked: SwiftUI drops a view's own state whenever it rebuilds
  /// the view (Overview's cards change columns at a width breakpoint), and the question went with it.
  private(set) var confirming: PendingConfirmation?
  /// The close-and-stop the bot reports, followed across reads for its steps' times and its
  /// refusal (`StopWatch`, the Bot card's steps).
  private(set) var stopWatch = StopWatch()
  /// The working entries followed across reads, for "Cancelled at broker" (`EntryCancelWatch`).
  private(set) var entryWatch = EntryCancelWatch()

  private var tasks: [Task<Void, Never>] = []
  /// Whether the app asked for reads (`start`), held while the sign-in shows (`needsSignIn`).
  @ObservationIgnored private var reading = false
  /// Counts connections (`reconnect`): an answer is applied only while the connection it was
  /// asked on is still this one (backlog A4), so a late answer from server A never replaces what
  /// the app shows of server B after a switch, even when B is A again.
  @ObservationIgnored private var link = 0
  /// The idempotency key of each command whose send lost its answer (backlog A3), kept until the
  /// API's receipt says whether it was queued and used again if the operator presses it again. In
  /// the app's one store (`CommandKeyStore`): on iPad the iPhone screens' model sends from the
  /// same keys, so a press after a lost send is never a second send under a new key.
  @ObservationIgnored @Injected(\.commandKeys) private var keyStore
  @ObservationIgnored @Injected(\.openPlaces) private var places
  private var keys: CommandKeys {
    get { keyStore.keys }
    set { keyStore.keys = newValue }
  }
  /// The title each lost send was pressed under ("Close ABCD position"), by its key.
  @ObservationIgnored private var lostTitles: [String: String] = [:]

  public init(baseURL: URL, token: String? = nil, signedIn: Bool = false, demoDay: Bool = false) {
    self.address = baseURL
    self.token = token
    self.signedIn = signedIn
    self.demoSwitch = demoDay
    let shown = DemoDay.address(baseURL, demo: demoDay)
    self.client = Container.shared.apiClient(APIClient.Endpoint(baseURL: shown, token: demoDay ? nil : token,
      signedIn: signedIn && !demoDay && baseURL == BotAddress.url))
  }

  // MARK: derived

  public var status: StatusV1? { response?.status }
  /// The status while it still stands: the last read came through and the bot wrote it lately.
  /// What says that something is allowed or in order now reads this one, never a silent bot's
  /// last status.
  var standingStatus: StatusV1? { response?.stale == false && fetchError == nil ? status : nil }
  /// The bot's last told state is not known to be its state now.
  var botUnheard: Bool { response?.unheard(readFailed: fetchError != nil) == true }
  public var headline: Headline {
    Headline.make(response: response, readFailed: readFailure != nil, run: botRun, now: botNow)
  }
  /// The headline before the link was lost, for the room it keeps while the title bar says the loss.
  var headlineBeforeLoss: Headline {
    response == nil ? headline : Headline.make(response: response, readFailed: false, run: botRun, now: botNow)
  }
  /// The bot rests by its schedule (off until its next session, or about to start): nothing it
  /// reads changes then.
  public var restsBySchedule: Bool { botRun?.calm == true }
  /// The bot is silent when it should answer, so nothing it last read is known to hold now.
  public var botSilent: Bool { response?.silentUnexpectedly(run: botRun) == true }
  /// How far the last status can be trusted now (TickrKit `StatusAge`); nil before the first.
  var statusAge: StatusAge? {
    StatusAge.of(response, readFailed: fetchError != nil, offBySchedule: restsBySchedule)
  }
  /// What is known of the bot now (TickrKit `BotHearing`); nil before the first status.
  var hearing: BotHearing? {
    response?.hearing(readFailed: fetchError != nil, offBySchedule: restsBySchedule)
  }
  /// The bot's run by its schedule (TickrKit `BotRun`): off, starting or silent; nil while the
  /// schedule is unknown or the last status holds a position or an entry order.
  public var botRun: BotRun? {
    let staleSeconds = settings.map { NSDecimalNumber(decimal: $0.statusStaleSeconds.value).doubleValue }
    return BotRun.make(response: response, staleSeconds: staleSeconds, now: botNow)
  }
  /// The facts beside the live `headline` (mockup v108): the gate of the status, and the countdown
  /// to the next start or end of the bot's trading day from /jobs, on the bot's clock.
  func headlineFacts(_ headline: Headline) -> HeadlineBanner.Facts {
    let boundary = jobs?.dayBoundary
    let offset = botClockOffset
    return HeadlineBanner.Facts(gate: EntryGate.make(status, headline: headline)) { local in
      // Off by its schedule the headline names the bot's start; the market's open would only
      // compete with it (mockup v190, page p-off).
      headline.calm ? nil : SessionCountdown.make(boundary: boundary, now: local.addingTimeInterval(offset))
    }
  }
  /// What every section says about the link to the bot: last known data under a banner, or a
  /// notice when nothing was read (TickrKit `ConnectionState`).
  public var connectionState: ConnectionState {
    ConnectionState.make(configured: true, response: response, failure: readFailure, lastSuccess: lastReadAt)
  }
  /// Seconds between two reads of /status: the server's poll_seconds once it answered, at least
  /// one second.
  public var pollSeconds: Double {
    max(response.map { NSDecimalNumber(decimal: $0.pollSeconds.value).doubleValue } ?? Pace.initialPollSeconds, 1)
  }
  /// What the connection card says, counting down to the next read.
  /// What the apps say about the link (board ConnState), counting down to the next read. Its
  /// countdown and times follow the clock in the views; this follows the reads.
  public var connectionMessage: ConnectionMessage? {
    let facts = LinkFacts(reads: reads, nextRead: nextReadAt, host: baseURL.host() ?? "",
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
  /// This moment on the bot's clock.
  public var botNow: Date { botTime(now()) }
  /// The moment prices are judged at, on the bot's clock: now while the link is live; while it is
  /// down, the last answer's, so the screens keep the figures as of then (board PSockConn,
  /// variant D) instead of dropping them to "—" a few seconds into the cut.
  public var pricesAt: Date { connectionMessage?.lastAnswer.map(botTime) ?? botNow }
  /// A moment of this Mac's clock (a TimelineView's tick) on the bot's clock.
  public func botTime(_ local: Date) -> Date { local.addingTimeInterval(botClockOffset) }
  /// The bot's trading day: today in New York on the bot's clock.
  public var today: WireDate { WireDate(newYorkDateOf: botNow) }
  public var isLive: Bool { selectedDay == nil || selectedDay == today }

  /// The shown recorded day as GET /days lists it; nil for today and until the days are read.
  var shownSummary: DaySummary? { isLive ? nil : days.first { $0.day == shownDay } }

  /// Whether the bot has `part` of the shown recorded day: a card of a part it lacks is not shown.
  func recorded(_ part: DayPart) -> Bool { shownSummary?.has(part) ?? true }
  public var shownDay: WireDate { selectedDay ?? today }

  /// The live day, with a status the app can trust (read without error and not stale).
  public var isCurrent: Bool { isLive && standingStatus != nil }
  /// The status is of now and says the bot runs: a state this app does not know is not one.
  var runsNow: Bool { isCurrent && status?.botState == .running }
  /// The bot runs and may buy: only then an empty list of positions waits for a setup.
  public var waitsForSetup: Bool { runsNow && status?.entryBlock == nil }

  /// Today's trading as the Trades calendar's today tile marks it: a change (a trade closed, a
  /// position opened or closed) is one pulse of the tile; nil without a status.
  public var todayEvent: [Int]? {
    guard let status else { return nil }
    return [status.tradesToday.count, status.positions.count]
  }

  /// Commands make sense only for the live day with a status the app can trust.
  public var commandsEnabled: Bool { isCurrent && !sending && !linkLost }

  /// The bot cannot be reached, by the reads or by a send and a read that both failed.
  var linkLost: Bool { fetchError != nil || reads.restsCommands }

  public var positions: [PositionRow] {
    guard isLive, let status else { return [] }
    return rows(status)
  }

  /// The symbols of `positions`, in their order, without building the rows (their bars and
  /// marks): for readers that need only which symbols are open.
  public var positionSymbols: [String] {
    guard isLive, let status else { return [] }
    return status.positions.map(\.symbol)
  }

  /// The rows of the status's open positions, whatever day the window shows.
  private func rows(_ status: StatusV1) -> [PositionRow] {
    status.positions.map { position in
      let since = position.openedAt.date.addingTimeInterval(-Self.barSeconds)
      let read = barsBySymbol[position.symbol]?.bars ?? []
      let bars = read.filter { $0.start.date >= since }
      let last = read.last
      let fresh = last.map { barIsFresh(start: $0.start.date, now: pricesAt) } ?? false
      return PositionRow(position: position, lastBarClose: fresh ? last?.close.value : nil, lastBarAt: last?.start.date,
        closes: [position.entryPrice.value] + bars.map(\.close.value),
        closeTimes: [position.openedAt.date] + bars.map { $0.start.date.addingTimeInterval(Self.barSeconds) },
        latestClose: last?.close.value,
        live: livePrice(position.symbol))
    }
  }

  /// Open positions with no running bot behind them (TickrKit `Unattended`).
  public var unattendedPositions: Unattended? { Unattended.make(response) }

  /// What an alarm above a section, or in the place of Overview's headline, is about.
  enum ScreenAlarm: Equatable {
    /// Open positions no bot watches.
    case unattended(Unattended)
    /// A running bot holds a position without a stop.
    case missingStop
  }

  /// The alarm above the shown section. Overview says each itself while it shows today: a stopped
  /// bot's positions in their own panel (`StoppedPositionsPanel`), a missing stop in its headline and
  /// any other in the headline's place (`headlineAlarm`).
  var screenAlarm: ScreenAlarm? {
    // The Symbols screen in Overview's place has no headline.
    let saidThere = section == .overview && symbolsTab == nil && isLive
    if let unattended = unattendedPositions { return saidThere ? nil : .unattended(unattended) }
    let missing = fetchError == nil && response?.stopAlarmEverywhere == true && !saidThere
    return missing ? .missingStop : nil
  }

  /// The alarm that takes the place of Overview's headline: open positions of a bot that is silent or
  /// in a state this app does not know. Beside the day's result nothing under it moves; in a narrow
  /// window it is taller than the headline, and the cards go down by the difference.
  var headlineAlarm: ScreenAlarm? {
    guard isLive, let unattended = unattendedPositions, unattended.reason != .stopped else { return nil }
    return .unattended(unattended)
  }

  /// The headline says something `headlineAlarm` does not (a position without a stop, a missing broker
  /// account), so it stands under it. From the last answer alone: a lost link hides it, in its place.
  var headlineAddsToAlarm: Bool {
    headlineAlarm != nil && Headline.addsToUnattended(response)
  }

  /// No new price comes from the bot (TickrKit `StatusResponseV1.pricesStand`), so nothing is "live".
  public var pricesStand: Bool { isLive && response?.pricesStand == true }

  /// What is left of today's daily loss limit after realized losses and open reservations, as
  /// the bot computes it; nil while the status is unknown or the bot cannot compute it.
  public var dailyRoom: Decimal? { status?.dailyRoomUsd?.value }

  /// A captured M1 bar is current while it can still be the newest completed bar: the bot keeps
  /// completed bars only, so the next one closes a full bar after it. It stays current for one bar
  /// plus the server's `status_stale_seconds` after its close. Without settings nothing is current.
  func barIsFresh(start: Date, now: Date) -> Bool {
    guard let settings else { return false }
    return Self.barIsCurrent(start: start, now: now,
      staleSeconds: NSDecimalNumber(decimal: settings.statusStaleSeconds.value).doubleValue)
  }

  static func barIsCurrent(start: Date, now: Date, staleSeconds: TimeInterval) -> Bool {
    let barClose = start.addingTimeInterval(barSeconds)
    return now.timeIntervalSince(barClose) <= barSeconds + staleSeconds
  }

  /// Length of one captured bar (M1).
  static let barSeconds: TimeInterval = 60
  /// Calendar days of the performance card, counting the shown day (the design's "30 days").
  static let performanceDays = 30

  /// Trades of the shown day: live from status for today, else from the day document.
  public var shownTrades: [DayTrade] {
    if isLive { return todayDocument?.trades ?? [] }
    return dayDocument?.trades ?? []
  }

  /// What each closed trade of the shown day made, for the journal's sales.
  public var shownSales: [Board.SaleResult] {
    isLive ? Board.sales(today: status?.tradesToday, recorded: nil) : Board.sales(today: nil, recorded: shownTrades)
  }

  /// The shown day's document (its closed trades and its recorded symbols) was not read yet: an
  /// empty list then says nothing about the day, so no card calls the day empty.
  var dayUnread: Bool { isLive ? todayDocument == nil : dayDocument == nil }
  /// Why it could not be read, in the person's language; nil while the read is under way.
  var dayUnreadCause: String? { dayUnread ? (isLive ? historyError : dayError) : nil }

  /// A picked past day whose trades are still being read: its result and counts are not known
  /// yet, so the cards show a skeleton, never a zero.
  public var dayPending: Bool { shownDayState == .loading }
  /// The same for the picked day's flow.
  public var flowPending: Bool { !isLive && flowAwaited }
  /// The bot has not answered for the shown day's flow yet, on the live day too: neither with the
  /// flow nor with a failure of its own. A read lost with the link is no answer: the next one is
  /// awaited, and the card keeps its height meanwhile.
  var flowAwaited: Bool { flow == nil && flowError == nil }

  /// The shown day's trades and positions are known: on the live day only from a status. Without
  /// one the counts, results and slots are unknown, never zero.
  var dayKnown: Bool { !isLive || status != nil }

  public var shownResult: Decimal {
    if isLive { return status?.resultTodayUsd.value ?? 0 }
    return dayDocument?.resultUsd.value ?? 0
  }

  /// Today's result with the open positions at their current price: each row's `unrealized` (the
  /// live bid, else a fresh bar's close) on top of the closed trades (`Board.todayResult`). Nil
  /// before a status and while any row has no current price ("—", never the closed trades alone).
  public var todayTotal: Decimal? {
    todayResultParts?.total
  }

  /// Today's result in its two parts, whatever day is picked; nil as `todayTotal`.
  var todayResultParts: Board.DayParts? {
    guard let status else { return nil }
    let open = rows(status).reduce(into: [String: Decimal]()) { found, row in found[row.id] = row.unrealized }
    return Board.todayParts(status, open: open)
  }

  /// What stands in for `todayResultParts` while it waits for prices (`Board.todayPartsWaiting`).
  var todayWaitingParts: Board.DayParts? {
    status.map { Board.todayPartsWaiting($0, sample: Decimal(SkeletonSample.price)) }
  }

  /// The shown day's result as Today shows it: `todayTotal` live (nil until every open position
  /// has a current price), a recorded day's as recorded.
  public var shownDayTotal: Decimal? {
    isLive ? todayTotal : shownResult
  }

  /// Today's result in its two parts for the Today ring (board PTodayRing): nil before a status
  /// and while any open position has no current price; a recorded day's closed trades only.
  public var shownDayParts: Board.DayParts? {
    isLive ? todayResultParts : Board.DayParts(closed: shownResult, open: 0)
  }

  /// The shown result does not count the broker's fees yet: today before the bot has read every
  /// fill's fees, or a recorded day with a trade whose fees are not recorded (its result is gross).
  public var shownResultBeforeFees: Bool {
    if isLive { return status?.resultBeforeFees ?? false }
    guard let dayDocument else { return false }
    return !dayDocument.trades.isEmpty && dayDocument.resultNetUsd == nil
  }

  /// Running sum of trade results through the day, starting at 0, for the sparkline.
  public var cumulativeResults: [Double] {
    var sum: Decimal = 0
    var values: [Double] = [0]
    let results: [Decimal] = isLive
      ? (status?.tradesToday.map(\.resultUsd.value) ?? [])
      : shownTrades.map(\.resultUsd.value)
    for value in results {
      sum += value
      values.append(NSDecimalNumber(decimal: sum).doubleValue)
    }
    return values
  }

  public var shownTradeCount: Int {
    isLive ? (status?.tradesToday.count ?? 0) : shownTrades.count
  }

  public var shownWins: Int {
    let results = isLive ? (status?.tradesToday.map(\.resultUsd.value) ?? []) : shownTrades.map(\.resultUsd.value)
    return results.filter { $0 > 0 }.count
  }

  public var shownLosses: Int {
    let results = isLive ? (status?.tradesToday.map(\.resultUsd.value) ?? []) : shownTrades.map(\.resultUsd.value)
    return results.filter { $0 < 0 }.count
  }

  /// The day picker stands still: the demo day is the only day while its switch is on.
  public var dayLocked: Bool { demoDay }

  /// Previous and next recorded days around the shown one (days are newest first); none while
  /// the day is locked.
  public var previousDay: WireDate? { dayLocked ? nil : days.map(\.day).first { $0 < shownDay } }
  public var nextDay: WireDate? { days.map(\.day).reversed().first { $0 > shownDay } }

  // MARK: lifecycle

  /// Whether the screens wait for this Mac to sign in with the bot (`MacSignInGate`): the bot's
  /// own address, no sign-in, no demo day. Nothing is read then: every read without a token
  /// would be a failed token check, and enough of them lock this address out at the bot.
  public var needsSignIn: Bool { !signedIn && !demoDay && address == BotAddress.url }

  public func start() {
    reading = true
    guard tasks.isEmpty, !needsSignIn else { return }
    tasks.append(followDayTurn())
    if let socket = client.liveSocket {
      followLive(socket)
      return
    }
    // The demo day, or an address without a sign-in (the Simulator's): read on a timer.
    tasks.append(Task { [weak self] in
      while !Task.isCancelled {
        guard let self else { return }
        await self.refreshStatus()
        try? await Task.sleep(for: .seconds(self.pauseBeforeNextRead()))
      }
    })
    tasks.append(Task { [weak self] in
      while !Task.isCancelled {
        guard let self else { return }
        await self.refreshHistory()
        try? await Task.sleep(for: .seconds(Pace.historySeconds))
      }
    })
    tasks.append(Task { [weak self] in
      while !Task.isCancelled {
        guard let self else { return }
        await self.refreshPositionBars()
        try? await Task.sleep(for: .seconds(Pace.barsSeconds))
      }
    })
    tasks.append(Task { [weak self] in
      while !Task.isCancelled {
        guard let self else { return }
        // Calm (a past day, or the bot resting): read once per `restSeconds`, but look every
        // `flowSeconds`, so the session's start is followed at once.
        let calm = !self.isLive || self.restsBySchedule
        if !calm || self.flowReadAt.map({ Date.now.timeIntervalSince($0) >= Pace.restSeconds }) ?? true {
          self.flowReadAt = Date.now
          await self.refreshFlow()
        }
        try? await Task.sleep(for: .seconds(Pace.flowSeconds))
      }
    })
    tasks.append(Task { [weak self] in
      while !Task.isCancelled {
        guard let self else { return }
        await self.refreshAccount()
        try? await Task.sleep(for: .seconds(Pace.accountSeconds))
      }
    })
    tasks.append(Task { [weak self] in
      while !Task.isCancelled {
        guard let self else { return }
        // No session, no new prices: the quotes are read again once the bot is up.
        // Looks again at the status's pace, so the quotes follow the session's start at once.
        guard !self.restsBySchedule else {
          try? await Task.sleep(for: .seconds(self.pollSeconds))
          continue
        }
        // Until the settings say how often (an older API has no /quotes), wait as the status does.
        let seconds = LiveQuotes.pollSeconds(self.settings)
        if seconds != nil { await self.quotes.refresh(self.client) }
        try? await Task.sleep(for: .seconds(seconds ?? self.pollSeconds))
      }
    })
  }

  /// Names of the model's followers on the live socket, one per group of reads.
  enum LiveOwner {
    /// The status line and everything that follows it.
    static let status = "mac.status"
    /// The day list and the shown day's trades, Not taken and performance.
    static let history = "mac.history"
    /// Today's bars of the open positions.
    static let bars = "mac.bars"
    /// The shown day's cards.
    static let flow = "mac.flow"
    /// The broker account.
    static let account = "mac.account"
    /// The live quotes.
    static let quotes = "mac.quotes"
    /// The jobs and the System card while Settings is open.
    static let settings = "mac.settings"
    /// The System card while a start is followed.
    static let start = "mac.start"
    /// The broker key's accounts while Settings is open.
    static let brokerAccounts = "mac.brokerAccounts"
    /// The Lab's replay while the Lab is open.
    static let lab = "mac.lab"
  }

  /// Signed in: each group of reads runs when the bot pushes a change of one of its routes on
  /// the live socket (`LiveSocket.follow`), and never on a timer.
  private func followLive(_ socket: LiveSocket) {
    let client = client
    tasks.append(Task { await socket.start() })
    tasks.append(Task { [weak self] in
      await socket.follow(LiveOwner.status, { [client.statusWatch] }, read: { [weak self] in await self?.refreshStatus() })
    })
    tasks.append(Task { [weak self] in
      await socket.follow(LiveOwner.history, { [weak self] in await self?.historyWatches() ?? [] }, read: { [weak self] in
        await self?.refreshHistory()
      })
    })
    tasks.append(Task { [weak self] in
      await socket.follow(LiveOwner.bars, { [weak self] in await self?.barsWatches() ?? [] }, read: { [weak self] in
        await self?.refreshPositionBars()
      })
    })
    tasks.append(Task { [weak self] in
      await socket.follow(LiveOwner.flow, { [weak self] in await self?.flowWatches() ?? [] }, read: { [weak self] in
        await self?.refreshFlow()
      })
    })
    tasks.append(Task { [weak self] in
      await socket.follow(LiveOwner.account, { [client.accountWatch] }, read: { [weak self] in await self?.refreshAccount() })
    })
    tasks.append(Task { [weak self] in
      await socket.follow(LiveOwner.quotes, { [client.quotesWatch] }, read: { [weak self] in await self?.refreshQuotes() })
    })
  }

  private func refreshQuotes() async {
    await quotes.refresh(client)
  }

  /// The day list, today's trades, and the shown day's Not taken and performance.
  private func historyWatches() -> [LiveSocket.Watch] {
    client.historyWatches(day: today) + [
      client.skippedWatch(day: shownDay),
      client.performanceWatch(from: shownDay.adding(days: 1 - Self.performanceDays), to: shownDay),
    ]
  }

  /// Today's bars of each open position.
  private func barsWatches() -> [LiveSocket.Watch] {
    (status?.positions.map(\.symbol) ?? []).map { client.barsWatch(symbol: $0, day: today) }
  }

  /// The shown day's cards.
  private func flowWatches() -> [LiveSocket.Watch] { client.flowWatches(day: shownDay) }

  /// The live price of `symbol` now, from the bot's quotes; nil when there is none (`LivePrice`).
  public func livePrice(_ symbol: String) -> LivePrice? {
    quotes.price(symbol, now: pricesAt, settings: settings)
  }

  /// The live price for a row of the shown day: none on a recorded day, which keeps its own prices.
  func shownPrice(_ symbol: String) -> LivePrice? { isLive ? livePrice(symbol) : nil }

  public func stop() {
    reading = false
    cancelReads()
  }

  private func cancelReads() {
    tasks.forEach { $0.cancel() }
    tasks = []
  }

  /// Point the app at another API address (Settings › Status and control). With the demo day on, the
  /// demo day behind the new address is shown.
  public func connect(to url: URL) {
    guard url != address else { return }
    address = url
    reconnect()
    followSignIn()
  }

  /// Point the screens at `endpoint` as it is, address and token (the iPad's connection after a
  /// sign-in or a change in its Settings). The same endpoint again changes nothing.
  public func connect(to endpoint: APIClient.Endpoint) {
    guard endpoint != self.endpoint else { return }
    address = endpoint.baseURL
    token = endpoint.token
    signedIn = endpoint.signedIn
    demoSwitch = false
    reconnect()
    followSignIn()
  }

  /// This Mac signed in with the bot (`SignInState`), or signed out: the screens read the bot
  /// again from nothing.
  public func use(signedIn: Bool) {
    guard signedIn != self.signedIn else { return }
    self.signedIn = signedIn
    reconnect()
    followSignIn()
  }

  /// Once the app asked for reads (`start`): they run while the screens show and pause while the
  /// sign-in shows.
  private func followSignIn() {
    guard reading else { return }
    if needsSignIn { cancelReads() } else { start() }
  }

  /// Turn the demo day on or off (Settings › Look and menu bar). On: the demo day, and the day picker
  /// stays on it. Off: back to the bot at `address`, on today.
  public func setDemoDay(_ on: Bool) {
    guard on != demoSwitch else { return }
    showing { demoSwitch = on }
  }

  /// The tour runs, or ended: the demo day while it runs; after it, back to what the switch says.
  public func setTouring(_ on: Bool) {
    guard on != touring else { return }
    showing { touring = on }
  }

  /// Makes `change` to what turns the demo day on or off, and reads again from nothing when the
  /// day shown changed.
  private func showing(_ change: () -> Void) {
    let was = demoDay
    change()
    guard demoDay != was else { return }
    reconnect()
    followSignIn()
  }

  /// The commands and keys kept for both layouts' models belong to the address read now.
  private func useServer() {
    keyStore.use(baseURL)
    desk.use(baseURL)
  }

  /// Start again from nothing on `baseURL`, on today: nothing read from the other address stays on
  /// screen or is kept for a day picked later.
  private func reconnect() {
    selectedDay = nil
    pastDays = PastDays()
    todayParts = nil
    // A question asked of the other address (or the other side of the demo switch) is never
    // answered here: it names a command for where the app no longer points.
    confirming = nil
    link += 1
    // Keys of the server before mean nothing at this one.
    entryWatch.forget()
    soldTogether.forget()
    startWatch?.cancel()
    useServer()
    lostTitles = [:]
    client = Container.shared.apiClient(endpoint)
    response = nil
    reads = ReadFailures()
    lastReadAt = nil
    settings = nil
    settingsError = nil
    quotes.clear()
    days = []
    daysRead = false
    historyError = nil
    dayDocument = nil
    dayError = nil
    todayDocument = nil
    barsBySymbol = [:]
    barsReadFor = []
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
    labReplay = nil
    labReplayError = nil
    labReplayRefusal = nil
    labReplayRefusedAt = nil
    skipped = nil
    skippedError = nil
    events = nil
    performance = nil
    performanceError = nil
    flow = nil
    flowRead = CardRead()
    watching = nil
    watchingRead = CardRead()
    symbols = nil
    symbolsError = nil
    movers = nil
    moversRead = CardRead()
    Task {
      await refreshStatus()
      await refreshHistory()
      await refreshAccount()
    }
  }

  // MARK: reads

  /// The device's network came back (`onNetworkReturn`): a link that is down is tried at once
  /// rather than at its next scheduled try. Nothing while the link is fine or the bot asked to
  /// wait.
  public func networkReturned() async {
    guard connectionMessage?.action == .tryNow else { return }
    _ = await tryNow()
  }

  /// Try now (board ConnState): reads /status at once, for at most `ReadFailures.tryLimitSeconds`.
  /// True when it answered. A read still on its way then is cancelled and counts as a try with no
  /// answer, so the popover says so instead of spinning on; the poll goes on at its own pace.
  public func tryNow() async -> Bool {
    // On the live socket: the bot sends the status again, or a socket that is down connects now.
    await client.liveSocket?.refresh([LiveOwner.status])
    let asked = link
    let before = lastReadAt
    let answered = await withTaskGroup(of: Bool?.self) { group in
      group.addTask { await self.refreshStatus() }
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

  /// Reads /status once. True only when this very read answered, on the connection still shown,
  /// with a current status: what a command needs right before it is sent (backlog A4). A failed
  /// read is false even while `ReadFailures` still hides it as a passing blip.
  @discardableResult
  public func refreshStatus() async -> Bool {
    useServer()
    let asked = link
    var current = false
    let started = now()
    do {
      let fresh = try await client.status().shown
      guard asked == link else { return false }
      current = !fresh.stale && fresh.status != nil
      let dayBefore = today
      let sold = sayFinishedCloses(previous: status, fresh: fresh.status)
      RowMotion.show(fresh, over: response) { response = fresh }
      stopWatch.read(fresh.status)
      entryWatch.read(fresh.status, now: now(), commandMaxAge: keepSeconds)
      desk.read(fresh)
      reads.answered(seconds: now().timeIntervalSince(started))
      lastReadAt = now()
      followBotClock(servedAt: fresh.servedAt.date)
      if today != dayBefore {
        // The bot's day is not the one assumed so far (the first status, a demo day, a new
        // session): today's trades and bars belong to the new day.
        todayDocument = nil
        barsBySymbol = [:]
        await refreshHistory()
      }
      resolveSentCommands(sold: sold)
      pushRegistrar.reached(endpoint)
      await settleLost()
      // The jobs for the headline's countdown: read once per bot day, and again once the bot's
      // day edge it named has passed (it then names the next one).
      if jobsReadDay != today || jobs?.dayBoundary.map({ $0.at.date <= botNow }) == true {
        jobsReadDay = today
        await refreshJobs()
        if jobs == nil { jobsReadDay = nil }
      }
      // Open positions whose bars were not read yet (the first status after launch, a new
      // position, a new day): read them now. Waiting for the bars poll left a position card
      // without its price rows for up to `Pace.barsSeconds`, and the rows then arriving grew the
      // card and moved the Safety card's commands under the operator's pointer.
      if let symbols = status?.positions.map(\.symbol), symbols != barsReadFor || barsDay != today {
        await refreshPositionBars()
      }
      // Counts come from status, the trade list from /days/<today>: when status shows a
      // trade the list lacks, read the list now instead of waiting for the history poll.
      if let count = status?.tradesToday.count, let document = todayDocument, count != document.trades.count {
        await refreshHistory()
      }
    } catch {
      guard asked == link else { return false }
      reads.failed(error, hadAnswer: lastReadAt != nil, at: now())
      // A build the bot no longer serves still hands it the push tokens: it may keep alerts.
      if error as? APIError == .updateRequired { pushRegistrar.reached(endpoint) }
    }
    // A stale status or a failed read turns commands off: an open question goes with them.
    withdrawIfCommandsOff()
    followOpenPositions()
    if response?.needsSettings(settings, readFor: settingsReadFor) ?? (settings == nil) { await refreshSettings() }
    return current && asked == link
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

  public func refreshSettings() async {
    let startedAt = response?.apiStartedAt
    let asked = link
    do {
      let read = try await client.settings()
      guard asked == link else { return }
      settings = read
      settingsReadFor = startedAt
      settingsError = nil
    } catch {
      guard asked == link else { return }
      settingsError = Self.describe(error) ?? settingsError
    }
  }

  public func refreshHistory() async {
    let asked = link
    do {
      let read = try await client.days().days
      guard asked == link else { return }
      days = read
      daysRead = true
      let document = try await client.day(today)
      guard asked == link else { return }
      todayDocument = document
      historyError = nil
    } catch {
      guard asked == link else { return }
      historyError = Self.describe(error) ?? historyError
    }
    async let skippedRead: Void = refreshSkipped()
    async let performanceRead: Void = refreshPerformance()
    _ = await (skippedRead, performanceRead)
  }

  /// Reads the Lab's replay; a refused read clears it, so an old result never reads as current.
  public func refreshLabReplay() async {
    let asked = link
    do {
      let read = try await client.labReplay()
      guard asked == link else { return }
      labReplay = read
      labReplayError = nil
      if let refused = labReplayRefusedAt, refused.state != read.state || refused.runId != read.runId
        || Date.now.timeIntervalSince(refused.at) >= Pace.labReplaySeconds {
        labReplayRefusal = nil
        labReplayRefusedAt = nil
      }
    } catch is CancellationError {
      return
    } catch {
      guard asked == link, !ErrorText.keepsShown(labReplay, after: error) else { return }
      labReplay = nil
      labReplayError = Self.describe(error) ?? labReplayError
    }
  }

  /// Starts the Lab's replay once, of strategy folder `version` (the active one when nil), then of
  /// `compare` over the same days, over the last sessions or `day` only; a refusal (a run going,
  /// the session open, no data) is kept as the reason, never retried.
  public func startLabReplay(version: String? = nil, compare: String? = nil, day: WireDate? = nil) async {
    let asked = link
    labReplayStarting = true
    defer { labReplayStarting = false }
    do {
      let started = try await client.startLabReplay(version: version, compare: compare, day: day)
      guard asked == link else { return }
      labReplay = started
      labReplayRefusal = nil
      labReplayRefusedAt = nil
      labReplayError = nil
    } catch APIError.refused(_, _, let cause) {
      guard asked == link else { return }
      labReplayRefusal = cause
      labReplayRefusedAt = (labReplay?.state, labReplay?.runId, .now)
    } catch {
      guard asked == link else { return }
      labReplayError = Self.describe(error) ?? labReplayError
    }
  }

  /// What strategy folder `version` would have done on `symbol`'s `day` (simulated, read-only):
  /// the document, or the API's refusal (the session is open) or the failed read in words.
  public func tradeWhatIf(symbol: String, day: WireDate, version: String) async -> TradeWhatIfAnswer {
    do {
      return .found(try await client.tradeWhatIf(symbol: symbol, day: day, version: version))
    } catch APIError.refused(_, _, let cause) {
      return .refused(cause)
    } catch {
      return .refused(ErrorText.text(error))
    }
  }

  /// Reads the replay until cancelled, more often while it runs; used while the Lab is open.
  /// Signed in, the bot pushes it instead.
  public func followLabReplay() async {
    if let socket = client.liveSocket {
      await socket.follow(LiveOwner.lab, { [client] in [client.labReplayWatch] }, read: { [weak self] in
        await self?.refreshLabReplay()
      })
      return
    }
    while !Task.isCancelled {
      await refreshLabReplay()
      let seconds = labReplay?.state == .running ? Pace.labReplayRunningSeconds : Pace.labReplaySeconds
      try? await Task.sleep(for: .seconds(seconds))
    }
  }

  /// Reads the jobs; a failed read clears them, so old times never read as current.
  public func refreshJobs() async {
    let asked = link
    do {
      let read = try await client.jobs()
      guard asked == link else { return }
      jobs = read
      jobsError = nil
    } catch is CancellationError {
      return
    } catch {
      guard asked == link else { return }
      jobs = nil
      jobsError = Self.describe(error) ?? jobsError
    }
  }

  /// Reads the System card; a failed read clears it, so an old state never reads as current.
  public func refreshSystem() async {
    let asked = link
    do {
      let read = try await client.system()
      guard asked == link else { return }
      system = read
      desk.read(read)
      systemError = nil
    } catch is CancellationError {
      return
    } catch {
      guard asked == link else { return }
      system = nil
      systemError = Self.describe(error) ?? systemError
    }
  }

  /// Reads the notification settings.
  public func refreshAlerts() async {
    await alertRouting.refresh(client)
  }

  /// Turns one alert kind on or off on one channel (PUT /alerts/routing): sent once, the answer
  /// shown; a refusal is kept in `alertRouting.changeError`.
  public func setAlertRoute(_ cell: AlertCell, on: Bool) async {
    await alertRouting.set(cell, on: on, client: client)
  }

  /// Turns every cell of a group card on one channel on or off as one change (PUT
  /// /alerts/routing with an array): all or nothing.
  public func setAlertRoutes(_ cells: [AlertCell], on: Bool) async {
    await alertRouting.set(all: cells, on: on, client: client)
  }

  /// Reads the trading rules.
  public func refreshTradingRules() async {
    await tradingRules.refresh(client)
  }

  public func refreshConfig() async {
    let asked = link
    do {
      let read = try await client.config()
      guard asked == link else { return }
      config = read
      configError = nil
    } catch {
      guard !Task.isCancelled, asked == link else { return }
      config = nil
      configError = Self.describe(error)
    }
  }

  /// Reads the jobs and the System card at the status poll rate until cancelled; used while
  /// Settings is open.
  public func followJobs() async {
    if let socket = client.liveSocket {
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
        ?? Pace.initialPollSeconds
      try? await Task.sleep(for: .seconds(max(seconds, 1)))
    }
  }

  public func refreshAccount() async {
    let asked = link
    do {
      let read = try await client.account()
      guard asked == link else { return }
      account = read
      tradingRules.keep(read.account)
      accountError = nil
    } catch {
      guard asked == link, !ErrorText.keepsShown(account, after: error) else { return }
      // A refused read never shows an older answer as current.
      account = nil
      accountError = Self.describe(error) ?? accountError
    }
  }

  /// Reads the broker key's accounts; a failed read clears them, so an old list never reads as current.
  public func refreshBrokerAccounts() async {
    let asked = link
    do {
      let read = try await client.brokerAccounts()
      guard asked == link else { return }
      brokerAccounts = read
      brokerAccountsError = nil
    } catch is CancellationError {
      return
    } catch {
      guard asked == link else { return }
      // A bot without the route (an older bot, the demo day) has no card at all; any other
      // failure is said on the card.
      brokerAccounts = nil
      brokerAccountsError = BrokerAccountCard.notServed(error) ? nil : Self.describe(error) ?? brokerAccountsError
    }
  }

  /// Reads the checks before live trading; a failed read clears them, so an old "ready" never
  /// reads as current.
  public func refreshReadiness() async {
    let asked = link
    do {
      let read = try await client.readiness()
      guard asked == link else { return }
      readiness = read
      readinessError = nil
    } catch is CancellationError {
      return
    } catch {
      guard asked == link else { return }
      // A bot without the route (an older bot, the demo day) has no checks to show.
      readiness = nil
      readinessError = ReadinessCard.notServed(error) ? nil : Self.describe(error) ?? readinessError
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

  /// Reads the broker keys and live trading until cancelled, while Settings shows them.
  func followBroker() async { await broker.follow(client: client) }

  /// Reads the checks before live trading until cancelled, while Settings shows them: an answer is
  /// about today, so one read when Settings opened would soon be an old one.
  public func followReadiness() async {
    while !Task.isCancelled {
      await refreshReadiness()
      try? await Task.sleep(for: .seconds(ReadinessCard.readSeconds))
    }
  }

  /// Reads the broker key's accounts whenever the bot writes them, until cancelled; used while
  /// Settings is open.
  public func followBrokerAccounts() async {
    if let socket = client.liveSocket {
      await socket.follow(LiveOwner.brokerAccounts, { [client] in [client.brokerAccountsWatch] }, read: { [weak self] in
        await self?.refreshBrokerAccounts()
      })
      return
    }
    while !Task.isCancelled {
      await refreshBrokerAccounts()
      let seconds = response.map { NSDecimalNumber(decimal: $0.pollSeconds.value).doubleValue }
        ?? Pace.initialPollSeconds
      try? await Task.sleep(for: .seconds(max(seconds, 1)))
    }
  }

  /// Reads the shown day's skipped ENTERs. An answer for a day no longer shown is dropped; a
  /// refused read clears the list, so an old one never reads as current.
  public func refreshSkipped() async {
    let day = shownDay
    let asked = link
    let read = await Self.outcome { [client] in try await client.skipped(day: day) }
    guard shows(day, asked: asked) else { return }
    apply(read, of: day, \.skipped, \.skippedError, kept: \.skipped)
  }

  /// Reads performance over the days that end on the shown day. An answer for a day no longer
  /// shown is dropped; a refused read clears it, so old figures never read as current.
  public func refreshPerformance() async {
    let day = shownDay
    let asked = link
    let read = await Self.outcome { [client] in
      try await client.performance(from: day.adding(days: 1 - Self.performanceDays), to: day)
    }
    guard shows(day, asked: asked) else { return }
    apply(read, of: day, \.performance, \.performanceError, kept: \.performance)
  }

  /// Ask again on a card's strip (board CardStale): reads the shown day's cards again, at most
  /// `ReadFailures.tryLimitSeconds`. True when that card's read answered.
  public func retry(_ card: CardStale.Card) async -> Bool {
    await client.liveSocket?.refresh([LiveOwner.flow])
    let finished = await ManualRead.limited { await self.refreshFlow() }
    guard finished else { return false }
    return switch card {
    case .funnel: flowRead.failure == nil
    case .movers: moversRead.failure == nil
    case .model: watchingRead.failure == nil
    }
  }

  /// The strips of the funnel, the fast movers and Watching closely, or nil while their reads
  /// answer.
  public var flowStale: CardStale? { flowRead.stale(.funnel, hasData: flow != nil) }
  public var moversStale: CardStale? { moversRead.stale(.movers, hasData: movers != nil) }
  public var watchingStale: CardStale? { watchingRead.stale(.model, hasData: watching != nil) }

  /// Reads the shown day's flow, watched symbols, symbols, fast movers and journal, all at once.
  /// An answer for a day no longer shown is dropped; a refused read clears its part, so an old one
  /// never reads as current.
  public func refreshFlow() async {
    let day = shownDay
    let asked = link
    async let flow = Self.outcome { [client] in try await client.flow(day: day) }
    async let watching = Self.outcome { [client] in try await client.watching(day: day) }
    async let symbols = Self.outcome { [client] in try await client.symbols(day: day) }
    async let movers = Self.outcome { [client] in try await client.movers(day: day) }
    async let events = Self.outcome { [client] in try await client.events(day: day) }
    let read = await (flow, watching, symbols, movers, events)
    guard shows(day, asked: asked) else { return }
    applyCard(read.0, of: day, \.flow, \.flowRead, kept: \.flow)
    applyCard(read.1, of: day, \.watching, \.watchingRead, kept: \.watching)
    apply(read.2, of: day, \.symbols, \.symbolsError, kept: \.symbols)
    applyCard(read.3, of: day, \.movers, \.moversRead, kept: \.movers)
    applyEvents(read.4, of: day)
  }

  /// Reads every card of the picked day at once (flow, watched symbols, symbols, fast movers,
  /// journal, Not taken, performance) and shows them together once all have answered,
  /// each with its document or its own cause (what cannot show at once shows
  /// its loader, then all of it at once, never cards popping in one by one). The API keeps a
  /// past day's answers once built (api/settled.py), so they normally all answer within
  /// milliseconds; a day it has not built yet it builds in one pass for all of them, so they
  /// answer together anyway, and a deadline after which some cards show alone would buy
  /// nothing. Until then each card shows what was kept of the day, else its loader. A newer
  /// pick cancels the reads; the periodic reads of the same day leave the cards alone meanwhile.
  func readDayCards() async {
    let day = shownDay
    let from = day.adding(days: 1 - Self.performanceDays)
    cardsRead += 1
    let read = cardsRead
    cardsDay = day
    let asked = link
    defer { if cardsRead == read { cardsDay = nil } }
    async let flow = Self.outcome { [client] in try await client.flow(day: day) }
    async let watching = Self.outcome { [client] in try await client.watching(day: day) }
    async let symbols = Self.outcome { [client] in try await client.symbols(day: day) }
    async let movers = Self.outcome { [client] in try await client.movers(day: day) }
    async let events = Self.outcome { [client] in try await client.events(day: day) }
    async let skipped = Self.outcome { [client] in try await client.skipped(day: day) }
    async let performance = Self.outcome { [client] in try await client.performance(from: from, to: day) }
    let cards = await (flow, watching, symbols, movers, events, skipped, performance)
    guard asked == link, day == shownDay, !Task.isCancelled else { return }
    applyCard(cards.0, of: day, \.flow, \.flowRead, kept: \.flow)
    applyCard(cards.1, of: day, \.watching, \.watchingRead, kept: \.watching)
    apply(cards.2, of: day, \.symbols, \.symbolsError, kept: \.symbols)
    applyCard(cards.3, of: day, \.movers, \.moversRead, kept: \.movers)
    applyEvents(cards.4, of: day)
    apply(cards.5, of: day, \.skipped, \.skippedError, kept: \.skipped)
    apply(cards.6, of: day, \.performance, \.performanceError, kept: \.performance)
  }

  /// Whether a single read's answer for `day` may be shown now: `day` is still shown and its
  /// cards are not being read together (`readDayCards` shows them all at once).
  private func shows(_ day: WireDate, asked: Int) -> Bool { asked == link && day == shownDay && cardsDay != day }

  /// One read's document, or why it failed; read off the main actor, shown on it.
  nonisolated static func outcome<Document: Sendable>(
    _ read: @Sendable () async throws -> Document
  ) async -> Result<Document, any Error> {
    do { return .success(try await read()) } catch { return .failure(error) }
  }

  /// Shows one read of `day`: its document (kept for the day too), or no document and its cause
  /// (a cause without words keeps the earlier one), so an old document never reads as current. Only
  /// without a link the shown one stays, if it is of `day` (`ErrorText.keepsShown`).
  private func apply<Document: DayDocument>(
    _ read: Result<Document, any Error>, of day: WireDate,
    _ document: ReferenceWritableKeyPath<AppModel, Document?>,
    _ cause: ReferenceWritableKeyPath<AppModel, String?>, kept: WritableKeyPath<DayParts, Document?>
  ) {
    switch read {
    case .success(let value):
      RowMotion.show(value as? any ListedRows, over: self[keyPath: document] as? any ListedRows) {
        self[keyPath: document] = value
      }
      self[keyPath: cause] = nil
      keep(day) { $0[keyPath: kept] = value }
    case .failure(let error) where ErrorText.keepsShown(self[keyPath: document], of: day, after: error):
      break  // the link's: the header speaks for it
    case .failure(let error):
      self[keyPath: document] = nil
      self[keyPath: cause] = Self.describe(error) ?? self[keyPath: cause]
    }
  }

  /// Shows one read of `day` for a card with a strip (board CardStale): its document (kept for the
  /// day too) and its time, or the cause, keeping what this day's reads showed, which the strip
  /// dates; a document from an earlier visit has no time and goes, so it never reads as current.
  private func applyCard<Document: DayDocument>(
    _ read: Result<Document, any Error>, of day: WireDate,
    _ document: ReferenceWritableKeyPath<AppModel, Document?>,
    _ card: ReferenceWritableKeyPath<AppModel, CardRead>, kept: WritableKeyPath<DayParts, Document?>
  ) {
    switch read {
    case .success(let value):
      RowMotion.show(value as? any ListedRows, over: self[keyPath: document] as? any ListedRows) {
        self[keyPath: document] = value
      }
      self[keyPath: card].answered(at: now())
      keep(day) { $0[keyPath: kept] = value }
    case .failure(let error):
      if self[keyPath: document] != nil, !self[keyPath: card].keeps(self[keyPath: document], of: day, after: error) {
        self[keyPath: document] = nil
        self[keyPath: card] = CardRead()
      }
      // The link's failure (the socket reconnecting after sleep) is no failure of the card's: the
      // header speaks for it.
      if !ErrorText.isLinkFailure(error) { self[keyPath: card].failed(Self.describe(error)) }
    }
  }

  /// Shows the read journal of `day`; a failed read, or another day's, clears it. Without a link the
  /// shown one stays, if it is of `day`.
  private func applyEvents(_ read: Result<DayEventsV1, any Error>, of day: WireDate) {
    if case .failure(let error) = read, ErrorText.keepsShown(events, of: day, after: error) { return }
    let shown = (try? read.get()).flatMap { $0.day == day ? $0 : nil }
    RowMotion.show(shown, over: events) { events = shown }
    if let read = events { keep(day) { $0.events = read } }
  }

  /// Starts reading the picked day. What was shown for the earlier pick goes at once, so the
  /// screen never shows the old day under the new title: a past day read before shows what was
  /// read of it, any other day its loading state, until the reads answer.
  private func beginDayLoad() {
    dayLoad?.cancel()
    let kept: DayParts? = if let selectedDay {
      pastDays.parts(of: selectedDay)
    } else {
      todayParts.flatMap { $0.day == today ? $0.parts : nil }
    }
    show(kept ?? DayParts())
    dayLoad = Task { await loadSelectedDay() }
  }

  /// The shown day's parts as they are now.
  private var shownParts: DayParts {
    DayParts(document: dayDocument, flow: flow, watching: watching, symbols: symbols, movers: movers,
      skipped: skipped, performance: performance)
  }

  /// Shows `parts` as the shown day's, with no read failure.
  private func show(_ parts: DayParts) {
    dayDocument = parts.document
    dayError = nil
    // Parts kept from an earlier visit carry no read time: a failed read then clears them.
    flow = parts.flow
    flowRead = CardRead()
    watching = parts.watching
    watchingRead = CardRead()
    symbols = parts.symbols
    symbolsError = nil
    movers = parts.movers
    moversRead = CardRead()
    skipped = parts.skipped
    skippedError = nil
    events = parts.events
    performance = parts.performance
    performanceError = nil
  }

  /// Midnight passed while today is shown: what was read of the day before goes, as for a picked day.
  private func dropOtherDays() {
    let shown: [(any DayDocument)?] = [flow, watching, symbols, movers, skipped, events, performance]
    if shown.contains(where: { $0.map { $0.documentDay != shownDay } ?? false }) { beginDayLoad() }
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

  /// Reads every part of the picked day at once: its trades, shown as soon as they come (the
  /// document every screen of a past day shows), and its cards, shown together
  /// (`readDayCards`). One after another, each waited for the ones before it, and the last (Not
  /// taken, performance) came seconds after the trades.
  private func loadSelectedDay() async {
    async let documentRead: Void = readSelectedDayDocument()
    async let cardsRead: Void = readDayCards()
    _ = await (documentRead, cardsRead)
  }

  /// Keeps `update` applied to what is kept of `day`, when it is a past day.
  private func keep(_ day: WireDate, _ update: (inout DayParts) -> Void) {
    pastDays.keep(day, today: today, empty: DayParts(), update)
  }

  /// Reads the picked past day's document into `dayDocument`, or its cause into `dayError`. An
  /// answer for a day no longer picked, or for another day than asked, is dropped.
  func readSelectedDayDocument() async {
    guard let day = selectedDay, day != today else {
      dayDocument = nil
      dayError = nil
      return
    }
    let asked = link
    do {
      let document = try await client.day(day)
      guard asked == link, day == selectedDay, !Task.isCancelled else { return }
      guard document.day == day else {
        dayDocument = nil
        dayError = String(localized: L10n.Trades.otherDayAnswered(day.text, document.day.text))
        return
      }
      dayDocument = document
      dayError = nil
      keep(day) { $0.document = document }
    } catch {
      guard asked == link, day == selectedDay, !Task.isCancelled else { return }
      dayDocument = nil
      dayError = Self.describe(error) ?? String(localized: L10n.Common.unavailable)
    }
  }

  /// What the shown day's trades are: today's (live), or the picked past day's being read,
  /// unavailable with a cause, or read.
  public enum ShownDayState: Equatable, Sendable {
    case live
    case loading
    case failed(String)
    case loaded(DayV1)
  }

  public var shownDayState: ShownDayState {
    if isLive { return .live }
    if let dayDocument { return .loaded(dayDocument) }
    if let dayError { return .failed(dayError) }
    return .loading
  }

  /// Reads the picked past day again (the Retry of its unavailable state): its trades first, then
  /// the rest of the day. The Retry cancels the pick's read still under way, so it reads the whole
  /// day again; reading only the trades left the day's other cards with a cancelled read's error.
  public func retryShownDay() {
    guard !isLive else { return }
    dayLoad?.cancel()
    dayError = nil
    dayLoad = Task { await loadSelectedDay() }
  }

  /// Reads today's bars of every open position where the Chart reads them (`DayBars`: market
  /// data, else the capture), so the Overview and the Chart show one price for one moment.
  public func refreshPositionBars() async {
    let symbols = status?.positions.map(\.symbol) ?? []
    barsReadFor = symbols
    barsDay = today
    let asked = link
    let client = client
    let day = today
    // All at once, each symbol's bars kept as its own read answers: a slow read holds back only
    // its own position, never a new one's.
    await withTaskGroup(of: (String, DayBars?).self) { group in
      for symbol in symbols {
        group.addTask {
          (symbol, try? await DayBars.read(client, symbol: symbol, day: day, today: day))
        }
      }
      for await (symbol, fresh) in group {
        // A failed read keeps the bars read before: the link going down shows the figures as of
        // then (`pricesAt`); a position never read still shows its entry and stop, "last" empty.
        // A read for the link before keeps nothing.
        guard asked == link, let fresh else { continue }
        // An answer the chart's budget left empty, or an older one, never replaces newer bars.
        if !Self.isOlder(fresh, than: barsBySymbol[symbol]) { barsBySymbol[symbol] = fresh }
      }
    }
    // A read for the link before stops here, so it never prunes the new link's bars.
    guard asked == link else { return }
    // Bars of closed positions are not kept.
    barsBySymbol = barsBySymbol.filter { symbols.contains($0.key) }
  }

  /// The price line of `symbol` on the Symbols screen's day, against `previousClose`
  /// (`SymbolDayLine`: the bot's stored bars, a chart read only without them).
  public func symbolDayLine(_ symbol: String, previousClose: Decimal?) async -> SymbolDayLine? {
    await SymbolDayLine.read(symbol, day: symbols?.day ?? shownDay, today: today,
      previousClose: previousClose, client: client)
  }

  /// Today's bars of an open position's symbol as the Overview last read them; nil for any other
  /// symbol.
  public func positionBars(_ symbol: String) -> DayBars? { barsBySymbol[symbol] }

  /// Whether `bars` end before `other` does (by their newest bar's start).
  static func isOlder(_ bars: DayBars, than other: DayBars?) -> Bool {
    guard let other, let theirs = other.newestStart else { return false }
    guard let ours = bars.newestStart else { return true }
    return ours < theirs
  }

  // MARK: day navigation

  public func showPreviousDay() { if let day = previousDay { selectedDay = day } }
  public func showNextDay() { selectedDay = nextDay.flatMap { $0 == today ? nil : $0 } }
  public func showToday() { selectedDay = nil }

  // MARK: commands

  /// Reads the System card until the followed start ends: it alone says that the checks before the
  /// start failed, as a bot that did not start writes no status.
  private func followStart() {
    startWatch?.cancel()
    startWatch = Task { [weak self] in
      if let socket = self?.client.liveSocket {
        await socket.follow(LiveOwner.start, { [weak self] in await self?.startWatches() ?? [] },
          read: { [weak self] in await self?.readStart() })
        return
      }
      while !Task.isCancelled, let self {
        await readStart()
        let seconds = response.map { NSDecimalNumber(decimal: $0.pollSeconds.value).doubleValue }
          ?? Pace.initialPollSeconds
        try? await Task.sleep(for: .seconds(max(seconds, 1)))
      }
    }
  }

  private func startWatches() -> [LiveSocket.Watch] { [client.systemWatch] }

  /// One read for `followStart`, which ends once the start is no longer followed.
  private func readStart() async {
    if desk.followsStart { await refreshSystem() }
    if !desk.followsStart { startWatch?.cancel() }
  }

  /// Start makes sense when the API answers and no current status says the bot is alive (a stale
  /// or missing status proves nothing; the API checks again and launchd never restarts a running job).
  public var canStartBot: Bool {
    guard !linkLost, response != nil, !botStarting, !sending else { return false }
    guard desk.phase(.start, sending: false) == .ready else { return false }
    guard let status, response?.stale == false else { return true }
    return status.botState == .stopped
  }

  /// Stop is the stop-bot command: the bot drains itself and refuses while a trade is open.
  public var canStopBot: Bool { commandsEnabled && status?.botState == .running && stopCard.phase == .ready }

  /// Asks the API to start the bot job on its host (POST /commands/start-bot), once.
  public func startBot() async {
    guard canStartBot else { return }
    desk.pressed(.start)
    if let ownerCheck {
      let liveBefore = tradesLive
      // The card says that it waits for the owner, not for the bot.
      desk.asking = .start
      let owner = await ownerCheck(nil, String(localized: L10n.Settings.startBotAction))
      desk.asking = nil
      guard owner else {
        desk.failed(.start, String(localized: L10n.Bot.ownerNotConfirmed).sentence)
        return
      }
      guard canStartBot else { return }
      // A status read during the check can turn paper into live: the check was decided without it.
      guard !Self.becameLive(nil, before: liveBefore, now: tradesLive) else {
        desk.failed(.start, String(localized: L10n.Bot.becameLive).sentence)
        return
      }
    }
    stopWatch.forget()
    botStarting = true
    defer { botStarting = false }
    let asked = link
    do {
      let answer = try await client.startBot()
      guard asked == link else { return }
      desk.started(answer, maxAge: keepSeconds)
      followStart()
    } catch {
      guard asked == link else { return }
      let outcome = CommandSend.outcome(of: error)
      if outcome.lostTheLink { reads.lostSend() }
      if outcome == .neverLeft {
        desk.failed(.start, String(localized: CommandCardText.notSentOffline(SignInDevice.current.connectionDevice)))
      } else {
        // Start has no key and no receipt to find out by whether it arrived.
        desk.failed(.start, CommandSend.startMayHaveArrived(error)
          ? String(localized: L10n.Bot.outcomeNotKnown).sentence
          : String(localized: CommandPress.start.note(ErrorText.text(error))))
      }
    }
    await refreshStatus()
  }

  /// A press of a bot command in `place`: a command that asks first only opens its question
  /// (`confirming`); pausing and resuming are sent at once. A `held` press comes from an action
  /// card, whose hold (or tap, for the protective ones) is the confirmation: it is sent at once,
  /// except that Stop the bot with positions open still asks what happens to them. Nothing is
  /// asked or sent while commands are off.
  func press(_ action: BotAction, in place: CommandPlace, held: Bool = false) {
    guard commandsEnabled else { return }
    // A new command: an earlier close-and-stop's refusal is no longer the news.
    stopWatch.forget()
    let choosing = action == .stopBot && !(status?.positions ?? []).isEmpty
    if action.needsConfirmation && (!held || choosing) {
      // Stop bot asks by what is open now: a choice with positions, the plain question without.
      let stop = action == .stopBot ? StopQuestion.asked(positions: status?.positions ?? []) : .confirm
      // The question already stands there: asked anew, its sheet would close and open again.
      if let open = confirming, open.action == action, open.place == place, open.stop == stop { return }
      confirming = PendingConfirmation(action: action, place: place, stop: stop)
    } else {
      Task { await send(action.command, title: action.title) }
    }
  }

  /// The operator's yes to `question`. Only the question still open, as last asked, is accepted: it is closed in
  /// the same step, and its own command (never another) goes to `send`, which checks again that
  /// commands are on. A withdrawn, replaced or already answered question sends nothing, so one
  /// question sends at most once. Returns the send, or nil when nothing is sent.
  /// A Stop bot asked with positions open is answered with a mode (Close and stop, Leave open)
  /// and sends it; without one it sends nothing.
  /// A press on an answer that only repeats the hold before it never gets here: its card refuses it
  /// (`HoldPlace.allows`).
  @discardableResult
  func accept(_ question: PendingConfirmation, mode: StopMode? = nil) -> Task<Void, Never>? {
    guard confirming == question else { return nil }
    let command: OperatorCommand
    switch (question.stop, mode) {
    case (.confirm, _): command = question.action.command
    case (.choose, let mode?): command = .stopBotMode(mode)
    case (.choose, nil): return nil
    }
    confirming = nil
    return Task { await send(command, title: question.action.title) }
  }

  /// Where an action's card stands: loading from the press until the bot's own answer, done for a
  /// moment once the bot carried it out, ready otherwise. Stop the bot counts its modes too.
  func phase(_ action: BotAction) -> ActionCard.Phase {
    action == .stopBot ? stopCard.phase : phase(of: action.command)
  }

  /// Start the bot's card and Stop's, as `phase(_:)`, with what each says while on its way.
  var startCard: (phase: ActionCard.Phase, line: LocalizedStringResource) { desk.start(sending: botStarting, response) }
  var stopCard: (press: CommandPress, phase: ActionCard.Phase, line: LocalizedStringResource) {
    desk.stop(sending: inFlight, response)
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

  /// Which of the bot's cards Overview's Bot card and Settings show.
  var botCards: CommandDesk.Cards {
    desk.cards(response, sending: inFlight, starting: botStarting, canStart: isLive && canStartBot)
  }

  /// Whether Overview's Bot card says that commands are off while the bot is silent. Only under
  /// cards that rest: Start works then. Not while the link is down: the connection banner says it.
  var saysCommandsAreOff: Bool {
    isLive && response?.silent == true && fetchError == nil && botCards != .start
  }

  /// Where a command's card stands that is no `BotAction` (the broker account's hold card), as
  /// `phase(_:)`.
  func phase(of command: OperatorCommand) -> ActionCard.Phase {
    desk.phase(.command(command), sending: inFlight == command)
  }

  /// The bot trades real money: its status names Production, or an environment the app does not
  /// know, or there is no status to say (never taken for paper).
  var tradesLive: Bool {
    guard let name = status?.environment, let environment = BotEnvironment(rawValue: name) else { return true }
    return environment == .production
  }

  /// Whether `command` (nil: starting the bot) needs the owner's check after its hold:
  /// only what lets the bot trade real money again, resuming entries or starting it, while it
  /// trades live. Stopping, closing (also closing a trade sold by hand) and cancelling lower the risk,
  /// and their hold confirms them.
  static func needsOwner(_ command: OperatorCommand?, live: Bool) -> Bool {
    guard let command else { return live }
    switch command {
    case .entryStop(let on): return !on && live
    case .cancelOwnOrders, .cancelEntry, .flatten, .flattenSymbol, .stopBot, .stopBotMode, .emergency, .soldByHand,
      .chooseAccount:
      return false
    }
  }

  /// Whether `command` needs the owner now (`live`) but did not by the status it was pressed in
  /// (`before`): the bot moved to live trading between the press and the send.
  static func becameLive(_ command: OperatorCommand?, before: Bool, now live: Bool) -> Bool {
    needsOwner(command, live: live) && !needsOwner(command, live: before)
  }

  /// A card's consequence line, followed by the owner's check where this device asks one after
  /// the hold ("… · then Touch ID").
  func cardLine(_ line: String, for command: OperatorCommand?) -> String {
    guard let ownerName, Self.needsOwner(command, live: tradesLive) else { return line }
    return String(localized: CommandCardText.thenBiometry(line, ownerName))
  }

  /// Closes `question` unanswered (Cancel or Escape); a newer question stays.
  func withdraw(_ question: PendingConfirmation) {
    if confirming?.id == question.id { confirming = nil }
  }

  /// Closes the question asked in `place`, if one is open: its window or panel closed, so it can
  /// no longer be answered there and must not come back when that place opens again.
  func withdrawQuestion(in place: CommandPlace) {
    if confirming?.place == place { confirming = nil }
  }

  /// Closes an open question once commands are off (a stale or failed status read, a recorded
  /// day, a command being sent): it was asked in a state that no longer holds.
  private func withdrawIfCommandsOff() {
    if !commandsEnabled { confirming = nil }
  }

  /// Keeps Stop's open choice to the positions open now: a symbol bought while it stands is named
  /// before it can be sold, and an answer to the earlier list no longer counts (`accept`). With the
  /// last position gone nothing is left to choose, and the question closes.
  private func followOpenPositions() {
    guard let question = confirming, question.stop != .confirm else { return }
    let stop = StopQuestion.asked(positions: status?.positions ?? [])
    if stop == .confirm { confirming = nil } else if stop != question.stop { confirming?.stop = stop }
  }

  /// Sends `command` once. Right before the send the status is read again (not the last poll),
  /// and nothing is sent unless that very read answered, on this connection, with a current
  /// status (backlog A4). The send carries one idempotency key per decision; a lost answer keeps
  /// it, says the outcome is unknown and is settled by the API's receipt, never by a send under a
  /// new key (backlog A3).
  public func send(_ command: OperatorCommand, title: String) async {
    desk.pressed(.command(command))
    // A confirmation alert can stay open while the status goes stale or the day changes:
    // check again at the moment of sending, never trust the state the alert was opened in.
    guard commandsEnabled else {
      show(SentCommand(id: UUID().uuidString, kind: command.kind, title: title, outcome: .refused,
        cause: String(localized: L10n.Bot.notSentUntrusted), warning: nil), of: command)
      return
    }
    // One send of a command at a time across both iPad layouts' models (`CommandKeyStore`).
    guard keyStore.begin(command) else {
      show(SentCommand(id: UUID().uuidString, kind: command.kind, title: title, outcome: .refused,
        cause: String(localized: L10n.Bot.alreadySending), warning: nil), of: command)
      return
    }
    let asked = link
    sending = true
    inFlight = command
    withdrawIfCommandsOff()
    defer {
      sending = false
      inFlight = nil
      keyStore.end(command)
    }
    // The owner first, while the buttons wait; the status read below comes after it, on the
    // connection the command was pressed on.
    let liveBefore = tradesLive
    if let ownerCheck {
      desk.asking = .command(command)
      let owner = await ownerCheck(command, title)
      desk.asking = nil
      guard owner else {
        show(SentCommand(id: UUID().uuidString, kind: command.kind, title: title, outcome: .refused,
          cause: String(localized: L10n.Bot.ownerNotConfirmed), warning: nil), of: command)
        return
      }
    }
    guard await refreshStatus(), asked == link else {
      if asked == link, readFailure?.cause == .offline { return showOffline(command, title) }
      show(SentCommand(id: UUID().uuidString, kind: command.kind, title: title, outcome: .refused,
        cause: String(localized: L10n.Bot.notSentUntrusted), warning: nil), of: command)
      return
    }
    // The check was decided by the status shown at the press; when the read just made says the
    // bot now trades live and this command needs the owner there, it was never asked for it.
    guard ownerCheck == nil || !Self.becameLive(command, before: liveBefore, now: tradesLive) else {
      show(SentCommand(id: UUID().uuidString, kind: command.kind, title: title, outcome: .refused,
        cause: String(localized: L10n.Bot.becameLive), warning: nil), of: command)
      return
    }
    let key = keys.key(for: command, now: now(), settings: settings)
    // A kept key too old to reuse is left behind: this press is a new decision.
    if let old = keys.unknown[command]?.key, old != key { lostTitles[old] = nil }
    let sentAt = now()
    let outcome = await CommandSend.send(command, key: key, client: client)
    guard asked == link else { return }
    switch outcome {
    case .queued(let accepted):
      keys.settled(command)
      lostTitles[key] = nil
      queued(accepted, command: command, title: title)
    case .refused(let cause):
      keys.settled(command)
      lostTitles[key] = nil
      show(SentCommand(id: UUID().uuidString, kind: command.kind, title: title, outcome: .refused,
        cause: String(localized: L10n.Bot.notSent(cause)), warning: nil), of: command)
    case .neverLeft:
      reads.lostSend()
      showOffline(command, title)
    case .unknown:
      keys.lost(command, key: key, at: sentAt)
      reads.lostSend()
      lostTitles[key] = title
      show(SentCommand(id: key, kind: command.kind, title: title, outcome: nil,
        cause: String(localized: CommandCardText.checkingSend), warning: nil, unknown: true), of: command)
    }
    await refreshStatus()
  }

  /// A queued command: kept until its outcome appears in the status, and shown.
  /// `shown` as in `CommandDesk.queued`.
  private func queued(
    _ accepted: CommandAcceptedV1, command: OperatorCommand, title: String, shown: StatusResponseV1? = nil
  ) {
    let answered = desk.queued(command, accepted.command, maxAge: keepSeconds, shown: shown)
    let record = SentCommand(id: accepted.command.commandId, kind: accepted.command.kind, title: title,
      outcome: nil, cause: nil, warning: accepted.warning)
    sent.insert(record, at: 0)
    desk.awaits(record.id, command, title: title)
    entryWatch.queued(accepted.command)
    if answered { return resolveSentCommands() }
    show(record, of: command)
  }

  /// How long a lost send's key is kept: the bot's command age limit, nil while it is not known.
  private var keepSeconds: Decimal? { settings?.commandMaxAgeSeconds?.value }

  /// Reads the receipt of every send whose answer was lost, after a good status read: queued goes
  /// on as any queued command, not queued is shown and its key dropped; a receipt that cannot be
  /// read leaves it unknown until the next read. A key past the bot's command age, or one whose
  /// receipt the API cannot serve, is dropped and shown as not known, to check the status before
  /// sending again. Not while a send is under way, which settles its own command.
  private func settleLost() async {
    guard !sending, keyStore.sending.isEmpty else { return }
    let before = keys.unknown
    for command in keys.expire(now: now(), settings: settings) {
      if let key = before[command]?.key { notKnown(command, key: key) }
    }
    let asked = link
    for (command, kept) in keys.unknown {
      let key = kept.key
      let outcome = await CommandSend.receipt(key: key, client: client)
      guard asked == link, keys.unknown[command] == kept else { return }
      let title = lostTitles[key] ?? Board.commandTitle(for: command)
      switch outcome {
      case .queued(let accepted):
        keys.settled(command)
        lostTitles[key] = nil
        queued(accepted, command: command, title: title, shown: response)
      case .notQueued:
        keys.settled(command)
        lostTitles[key] = nil
        show(SentCommand(id: key, kind: command.kind, title: title, outcome: .refused,
          cause: String(localized: L10n.Bot.notQueued), warning: nil), of: command)
      case .unserved:
        keys.settled(command)
        notKnown(command, key: key)
      case .unknown:
        continue
      }
    }
  }

  /// A lost send whose outcome can no longer be read: shown so, its key already dropped.
  private func notKnown(_ command: OperatorCommand, key: String) {
    let title = lostTitles.removeValue(forKey: key) ?? Board.commandTitle(for: command)
    show(SentCommand(id: key, kind: command.kind, title: title, outcome: .refused,
      cause: String(localized: L10n.Bot.outcomeNotKnown), warning: nil), of: command)
  }

  private func resolveSentCommands(sold: Set<String> = []) {
    guard let records = status?.recentCommands else { return }
    for index in sent.indices where sent[index].outcome == nil {
      if let record = records.first(where: { $0.commandId == sent[index].id }) {
        sent[index].outcome = record.outcome
        sent[index].cause = record.causeText
      }
    }
    // Also those the iPhone screens sent before the Duo was unfolded.
    for (title, record) in desk.outcomes(in: status, sold: sold) {
      show(sent.first { $0.id == record.commandId } ?? SentCommand(id: record.commandId, kind: record.kind,
        title: title, outcome: record.outcome, cause: record.causeText, warning: nil))
    }
  }

  /// Says each sale a close finished with this read, once, with those of closes that worked together
  /// with it. Returns their symbols.
  private func sayFinishedCloses(previous: StatusV1?, fresh: StatusV1?) -> Set<String> {
    let trades = soldTogether.read(previous: previous, fresh: fresh)
    if let words = SoldWords(trades, pastDay: !isLive) {
      let notice = SoldNotice(text: String(localized: words.title), detail: words.detail)
      soldNotice = notice
      toastTimers.start(notice.id.uuidString) { [weak self] in self?.dismissToast(notice.id.uuidString) }
    }
    return Set(trades.map(\.symbol))
  }

  /// Shows what became of `sent`: under its card when it was not carried out or that is not known,
  /// and in a toast when no window shows that card, or with a warning to read.
  private func show(_ sent: SentCommand, of command: OperatorCommand) {
    let press = CommandPress.command(command)
    if sent.unknown || sent.outcome == .refused { desk.failed(press, (sent.cause ?? sent.title).sentence) }
    if !desk.shows(press) || sent.warning != nil { show(sent) }
  }

  /// Shows `command` pressed without a network on this device; an earlier send of it whose answer was
  /// lost is still being found out.
  private func showOffline(_ command: OperatorCommand, _ title: String) {
    let lost = keys.unknown[command]?.key
    let line = keys.offlineLine(command, on: SignInDevice.current.connectionDevice)
    show(SentCommand(id: lost ?? UUID().uuidString, kind: command.kind, title: title,
      outcome: lost == nil ? .refused : nil, cause: String(localized: line), warning: nil, unknown: lost != nil), of: command)
  }

  /// The toast `id` goes: its time is up, or a tap or a swipe down on it (iPad). Any other stays.
  func dismissToast(_ id: String) {
    toastTimers.stop(id)
    if toast?.id == id { toast = nil }
    if soldNotice?.id.uuidString == id { soldNotice = nil }
  }

  private func show(_ command: SentCommand) {
    toast = command
    // The same command's outcome starts its time again.
    toastTimers.start(command.id) { [weak self] in self?.dismissToast(command.id) }
  }

  /// Nil for a cancelled read: callers keep the error they had (`describe(error) ?? old`), so a read
  /// cancelled by `stop()` never clears a real failure and makes stale data look current.
  static func describe(_ error: Error) -> String? {
    ErrorText.describe(error)
  }
}

/// The answer of another version on one trade: the simulated document, or why there is none.
public enum TradeWhatIfAnswer: Sendable, Equatable {
  case found(TradeWhatIfV1)
  case refused(String)
}

/// What the Mac read of one past day: its trades and every other part the screens show of it
/// (`AppModel.pastDays`). A part not read yet is nil.
struct DayParts: Sendable {
  var document: DayV1?
  var flow: FlowV1?
  var watching: WatchingV1?
  var symbols: SymbolsV1?
  var movers: MoversV1?
  var skipped: SkippedV1?
  var events: DayEventsV1?
  var performance: PerformanceV1?
}
