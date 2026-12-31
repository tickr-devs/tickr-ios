import Foundation
import Observation
import TickrDesign
import TickrKit

/// What the Chart tab shows: the recorded days, the chosen day's trades and symbols, and the
/// chosen symbol's bars as candles with the bot's indicator lines. Read-only history from the
/// bot's API (GET /days, /days/<date>, /bars); the phone never computes anything the bot acts on.
@MainActor
@Observable
final class ChartModel {
  enum Phase: Equatable {
    case idle
    case loading
    case failed(String)
    case loaded
  }

  /// Seconds between reloads of today's bars while the chart is on screen, when they come from
  /// the bot's capture. The bot captures one bar a minute, so a few reloads a minute keep the
  /// last candle current.
  static let liveReloadSeconds = 15.0
  /// Seconds between reads of market data (GET /chart: today's session and five sessions): the
  /// bot keeps them a while.
  static let rangeReloadSeconds = 60.0

  private(set) var phase = Phase.idle
  private(set) var days: [DaySummary] = []
  private(set) var day: DayV1?
  private(set) var bars: BarsV1?
  /// Today's session of the chosen symbol from market data (GET /chart, 1d): pre-market, regular
  /// session and after-hours; nil on a recorded day (its bars are the bot's capture).
  private(set) var dayChart: ChartV1?
  /// The chosen day. A longer range ends on `pastDay`: another one takes the last one's off at once.
  /// From no day yet to today the end stays the same, and so does the range already read.
  var selectedDay: WireDate? {
    didSet {
      guard pastDay != recorded(oldValue), rangeChart != nil || rangeFailure != nil else { return }
      rangeChart = nil
      rangeWarmup = nil
      rangeFailure = nil
      rebuild()
    }
  }
  /// The recorded day a longer range ends on; nil while today is chosen.
  var pastDay: WireDate? { recorded(selectedDay) }
  /// `day` when it is a recorded one; nil for today or no day.
  private func recorded(_ day: WireDate?) -> WireDate? {
    day == Container.shared.appModel().today ? nil : day
  }
  /// The chosen symbol. Another one takes the last one's candles off at once: they never stand
  /// under its name while its own are read, however long the bot takes to answer.
  var symbol: String? {
    didSet {
      guard symbol != oldValue else { return }
      barsFailure = nil
      comparison.show(symbol)
      rebuild()
    }
  }
  var timeframe = ChartRange.oneDay.openingInterval { didSet { rebuild() } }
  /// How far back the chart reaches: the chosen day's recorded bars, or market data over several
  /// sessions or months (GET /chart). Change it with `choose(period:)`.
  private(set) var range = ChartRange.oneDay
  /// The last candles read from GET /chart for the chosen symbol, range and interval, with the
  /// older pages read while scrolling back in front of them.
  private(set) var rangeChart: ChartV1?
  /// An older page is being read (`loadOlder`): one at a time.
  @ObservationIgnored private var readingOlder = false
  /// A longer read in the same candles whose earlier candles warm the lines up
  /// (`ChartRange.warmup`); nil when the range has none or that read failed.
  private(set) var rangeWarmup: ChartV1?
  /// The bot's newest minutes of the chosen symbol (GET /chart/live) while today's market data
  /// is shown, drawn over the last candles; nil otherwise or while the bot has none to give.
  private(set) var liveMinutes: ChartLiveResponseV1?
  /// Why the last GET /chart read failed, if it did (a 503 while market data is off): the
  /// refusal's cause alone, in the person's language.
  private(set) var rangeFailure: String?
  /// Why the chosen symbol's bars of the day could not be read after a switch to it; nil once they
  /// are. It stands in the chart's place: the symbols, the controls and the reload loop stay.
  private(set) var barsFailure: String?
  private(set) var series: ChartSeries? {
    // The readout's slot widths follow the candles: worked out once per new series, not on every
    // frame of a scrub (`ReadoutShapes` formats every volume).
    didSet { if series != oldValue { readoutShapes = ReadoutShapes(series?.candles ?? []) } }
  }
  /// The shapes of the readout's figures over all of `series`' candles.
  private(set) var readoutShapes = ReadoutShapes([])
  /// Real times of `series`' candles and the time axis labels beyond one day.
  private(set) var times = ChartTimes.day
  /// What the trading strategy decided on the chosen symbol that day.
  private(set) var decisions: DecisionsV1?
  /// Why the decisions could not be read, if they could not; the chart still shows.
  private(set) var decisionsFailure: String?
  /// The symbol and day `decisions` and `decisionsFailure` are about.
  private(set) var decisionsFor: DecisionsKey?

  private struct Board: Equatable {
    let url: URL
    /// The day the app showed (`AppModel.shownDay`) when it was read: the chart may stand on an
    /// earlier session.
    let shownDay: WireDate
    let day: WireDate?
  }

  private struct BarsRead: Equatable {
    let url: URL
    let symbol: String
    let day: WireDate
  }

  struct DecisionsKey: Hashable {
    let symbol: String
    let day: WireDate
  }

  /// The decisions of the chosen symbol and day, nil while they are unknown.
  var shownDecisions: DecisionsV1? {
    guard let decisions, decisions.symbol == symbol, decisions.day == selectedDay else { return nil }
    return decisions
  }

  /// Why the chosen symbol's and day's decisions could not be read.
  var shownDecisionsFailure: String? {
    guard let symbol, let selectedDay, decisionsFor == DecisionsKey(symbol: symbol, day: selectedDay) else {
      return nil
    }
    return decisionsFailure
  }
  /// The ATR line for `series`, one value per candle.
  private(set) var atr: [Double?] = []
  /// Moving averages, Bollinger, MACD, RSI and stochastic of `series`' candles.
  private(set) var studies = CandleStudies(candles: [])
  /// The replay of a finished day; while it is open the chart shows its minute instead of the day.
  let replay = ReplaySession()
  /// The person's drawings on the chosen symbol.
  let drawings = DrawingSession()
  /// The symbols compared with the chosen one.
  let comparison = ComparisonSession()
  /// The second chart beside this one, with its own symbol and period; nil with one chart.
  private(set) var second: ChartModel?
  /// The crosshair the two share, a new one for each second chart: what the first pointed at when the
  /// last one closed is no longer known.
  private(set) var link = ChartSync()
  /// Candles of the whole replayed day in the chosen minutes; nil outside a replay.
  private(set) var replaySlots: Int?
  /// The period shown before the replay, which it goes back to.
  @ObservationIgnored private var periodBefore: ChartPeriod?
  /// The symbol shown before the replay, for a chosen day without the one replayed last.
  @ObservationIgnored private var symbolBefore: String?

  init() {
    replay.drawn = { [weak self] in self?.rebuild() }
  }

  /// Number of the newest load of the days or a day (see `begin()`).
  @ObservationIgnored private var latestRequest = 0
  /// What the board on screen was last read whole for; nil once a part of it may be another bot's,
  /// day's or symbol's. A failed read keeps the board only while it is still for the same.
  @ObservationIgnored private var board: Board?
  /// The day's bars that answered last, since the read of a day began.
  @ObservationIgnored private var barsRead: BarsRead?
  /// The symbol the read of the days or a day opens on; nil once the person picked another meanwhile.
  @ObservationIgnored private var askedSymbol: String?
  /// The last read of the days failed over a chart already shown: `recover` reads them again.
  @ObservationIgnored private var missedRead = false

  /// Symbols with captured bars on the chosen day: open positions first, then the symbols traded
  /// that day, then the rest.
  var symbols: [String] {
    guard let day = listedDay else { return [] }
    return ChartSymbols.ordered(day.barSymbols, open: openSymbols, traded: day.trades.map(\.symbol))
  }
  /// The day whose symbols are listed: the replayed one once it is read, else the chosen one.
  var listedDay: DayV1? { replay.record ?? day }
  /// Symbols of the positions the bot holds, when the chosen day is the day of its status.
  var openSymbols: [String] {
    guard !replay.isOpen, let status = Container.shared.appModel().status,
      selectedDay == WireDate(newYorkDateOf: status.writtenAt.date) else { return [] }
    return status.positions.map(\.symbol)
  }
  /// The bot's open position on the chosen symbol, when the chosen day is the day of its status
  /// and that status is fresh; an old status proves nothing about what is open now.
  var openPosition: Position? {
    let app = Container.shared.appModel()
    guard app.isFresh, let symbol, openSymbols.contains(symbol) else { return nil }
    return app.status?.positions.first { $0.symbol == symbol }
  }
  /// What the chart draws as held: the open position, or in a replay what the bot held then.
  var holding: ChartHolding? {
    if replay.isOpen { return replay.frame?.position.map { ChartHolding($0) } }
    return openPosition.map { ChartHolding($0, in: Container.shared.appModel().status, current: true) }
  }
  /// Where the trading strategy began watching and said enter on the chosen symbol's candles,
  /// found in their real candles and drawn on the same candles back to back.
  var events: [ChartEvent] {
    guard !replay.isOpen, range == .oneDay, let series, let decisions = shownDecisions else { return [] }
    return ChartEvent.make(decisions.decisions, candles: times.realCandles, drawn: series.candles,
      fills: EntryFill.all(trades: trades, position: openPosition))
  }

  /// Seconds until today's chart is read again: at the market data's pace, else at the capture's.
  var todayReloadSeconds: TimeInterval {
    dayChart != nil ? Self.rangeReloadSeconds : Self.liveReloadSeconds
  }

  /// Today's session from the calendar (GET /jobs) on today's chart: the Day chart keeps the rest
  /// of the day to the extended close (mockup v113).
  var todaySession: SessionSpan? {
    guard isToday, let session = Container.shared.appModel().jobs?.session, session.day == selectedDay else {
      return nil
    }
    return SessionSpan(session)
  }
  /// Trades of the chosen symbol closed on the chosen day; in a replay those closed by its minute.
  var trades: [DayTrade] {
    replay.isOpen ? replay.frame?.closed ?? [] : day?.trades.filter { $0.symbol == symbol } ?? []
  }
  /// Whether the chart shows today in New York on the bot's clock, so its bars still grow; never
  /// in a replay, which takes nothing live.
  var isToday: Bool { !replay.isOpen && selectedDay == Container.shared.appModel().today }

  /// The days that can be replayed, newest first.
  var replayDays: [DaySummary] { ReplaySession.days(days, today: Container.shared.appModel().today) }

  /// The day the replay opens on: the chosen one when it is over, else the last finished one.
  var dayToReplay: WireDate? {
    let days = replayDays
    return (days.first { $0.day == selectedDay } ?? days.first)?.day
  }

  func startReplay(_ url: URL) async {
    guard let day = dayToReplay else { return }
    await playDay(day, from: url)
  }

  /// Replays `day` of the chosen symbol, in minutes per candle.
  func playDay(_ day: WireDate, from url: URL) async {
    guard let symbol else { return }
    // One tool at a time.
    drawings.close()
    comparison.close()
    closeSecond()
    if !replay.isOpen {
      periodBefore = period
      symbolBefore = symbol
      if period?.isMinutes != true { choose(period: .minutes(minutes)) }
    }
    await replay.open(symbol, day: day, from: client(url))
  }

  /// Back to the chosen day in the period shown before, read again at once: the chart took nothing
  /// live meanwhile, and nothing of a symbol picked in the replay, which a longer period needs read
  /// too for the minutes chosen after it.
  func endReplay(_ url: URL?) async {
    let shown = board
    leaveReplay()
    guard let url, range == .oneDay || !holdsDayBars else { return }
    // The bars are read here, and a failure is said in the chart's place: the board stands.
    board = shown
    await loadShown(url)
  }

  /// Closes the replay: the period shown before, and a symbol the chosen day has.
  private func leaveReplay() {
    guard replay.isOpen else { return }
    replay.close()
    if let periodBefore { choose(period: periodBefore) }
    if let day, let symbol, !day.barSymbols.contains(symbol) { self.symbol = symbolBefore }
    periodBefore = nil
    symbolBefore = nil
    // A symbol picked in the replay had no bars of the day read: there is nothing of it to keep.
    if !holdsDayBars { board = nil }
  }

  // MARK: two charts

  /// Opens the second chart on the same symbol in five-minute candles, or one-minute ones beside a
  /// first chart of five.
  func openSecond() {
    guard second == nil, symbol != nil else { return }
    // One tool at a time.
    drawings.close()
    comparison.close()
    let beside = Container.shared.chartModel()
    beside.liveOwner = Self.secondLiveOwner
    beside.choose(period: .minutes(period == .minutes(.m5) ? .m1 : .m5))
    link = ChartSync()
    second = beside
  }

  func closeSecond() { second = nil }

  /// Takes the day `main` shows, and its symbol where this chart has none or the day lacks its own,
  /// then reads its own candles; what `main` has not read yet, this chart waits for.
  func stand(beside main: ChartModel, from url: URL?) async {
    if selectedDay != main.selectedDay {
      bars = nil
      dayChart = nil
      barsFailure = nil
      clearDecisions()
    }
    days = main.days
    day = main.day
    selectedDay = main.selectedDay
    phase = main.phase
    guard let day, let url else { return rebuild() }
    if symbol.map(day.barSymbols.contains) != true { symbol = main.symbol }
    rebuild()
    await loadShown(url)
  }

  /// Reads the chosen symbol's bars of the chosen day; a failure stands in the chart's place while
  /// no candle does.
  private func loadShown(_ url: URL) async {
    let asked = symbol
    do {
      try await loadBars(url)
    } catch is CancellationError {
      return
    } catch {
      if asked == symbol, series == nil || !holdsDayBars { barsFailure = ErrorText.cause(error) }
    }
  }

  /// The symbol's live bid (GET /quotes) while today is shown; nil otherwise or without a live
  /// quote, and then the last closed candle stands for the price.
  var livePrice: Double? { quote.map { NSDecimalNumber(decimal: $0.bid).doubleValue } }
  /// The symbol's live bid and ask (GET /quotes) while today is shown.
  var quote: LivePrice? {
    guard isToday, let symbol else { return nil }
    return Container.shared.appModel().livePrice(symbol)
  }
  /// The candles with their lines, nil while there are none to draw.
  var drawnSeries: ChartSeries? { drawnCandles == nil ? nil : series }
  /// The candles on screen, nil while none are drawn yet.
  var drawnCandles: [Candle]? {
    guard let candles = series?.candles, !candles.isEmpty else { return nil }
    return candles
  }
  /// Whether the shown price follows the market: today's one-day chart, whose bars are read again
  /// all the time, or a longer period with the bot's live bid or newest minutes. A longer period
  /// without them stands still.
  var followsLive: Bool { isToday && (range == .oneDay || livePrice != nil || liveMinutes != nil) }
  /// Whether the chart may say "Live": the price follows the market and a candle of it is drawn.
  /// Not while the bars load, nor on a day without a candle yet.
  var barsAreLive: Bool { followsLive && drawnCandles != nil }
  /// The header's price: the live bid where the bot's quotes have one, whatever the period, else
  /// `close`, the last drawn candle's.
  func headerPrice(close: Double) -> Double { livePrice ?? close }
  /// The chosen symbol's previous close while today is shown (`DayChange`); nil otherwise or when
  /// no screener listed it today.
  var previousClose: Decimal? {
    guard isToday, let symbol else { return nil }
    return DayChange.previousClose(symbol, flow: Container.shared.appModel().flow)
  }
  /// The demo day is on: the chart stays on its day (the API's today).
  var dayLocked: Bool { Container.shared.appModel().connection.showsDemo }

  /// The bot's API at `url`, from the container, with the paired token only where it may go.
  private func client(_ url: URL) -> APIClient {
    Container.shared.apiClient(Container.shared.appModel().connection.endpoint(for: url))
  }

  /// Follows the app's shown day, picked on Home,
  /// when the chart has that day recorded.
  func follow(_ url: URL) async {
    let shown = Container.shared.appModel().shownDay
    guard !dayLocked, shown != selectedDay, days.contains(where: { $0.day == shown }) else { return }
    leaveReplay()
    await show(shown, from: url)
  }

  /// Load the days list and the newest day, keeping the chosen day and symbol when still listed. A
  /// failed read leaves the chart already shown where it is (each visit to the tab reads again, and
  /// the chart may be in use by the time the read fails).
  func load(_ url: URL, preferring preferred: String?) async {
    leaveReplay()
    let request = begin()
    askedSymbol = preferred
    if board?.url != url { board = nil }
    phase = .loading
    do {
      let listed = try await client(url).days().days
      guard request == latestRequest else { return }
      days = listed
      let shown = Container.shared.appModel().shownDay
      if dayLocked {
        // The demo day is the newest the demo has recorded.
        selectedDay = days.first?.day
      } else if days.contains(where: { $0.day == shown }) {
        // The app's one shown day, as every tab.
        selectedDay = shown
      } else if selectedDay == nil || !days.contains(where: { $0.day == selectedDay }) {
        // Today unrecorded: the last session, never a weekend or holiday the bot happened to run on.
        selectedDay = (days.lastSession ?? days.first)?.day
      }
      try await loadDay(url, request: request)
      guard request == latestRequest else { return }
      phase = .loaded
      board = Board(url: url, shownDay: shown, day: selectedDay)
      missedRead = false
    } catch is CancellationError {
      return
    } catch {
      guard request == latestRequest else { return }
      missedRead = keepsBoard(url)
      phase = missedRead ? .loaded : .failed(ErrorText.text(error))
    }
  }

  /// Whether the board on screen still answers what a failed read of `url` asked for: the same bot
  /// and day, and the symbol asked for or the one picked meanwhile. A period or a symbol picked
  /// meanwhile is read by itself and says its own failure in the chart's place.
  private func keepsBoard(_ url: URL) -> Bool {
    guard day != nil, askedSymbol == nil || askedSymbol == symbol else { return false }
    return board == Board(url: url, shownDay: Container.shared.appModel().shownDay, day: selectedDay)
  }

  /// Switch to another recorded day; none while the demo day is on. The day becomes the app's
  /// shown day, so every tab follows it.
  func show(_ day: WireDate, from url: URL) async {
    guard !dayLocked else { return }
    let request = begin()
    selectedDay = day
    let app = Container.shared.appModel()
    app.selectedDay = day == app.today ? nil : day
    // The last day's trades, symbols and candles must not stay on screen under the new date while
    // its answer is on the way (a recorded day can take many seconds): the chart shows loading.
    self.day = nil
    board = nil
    askedSymbol = symbol
    bars = nil
    dayChart = nil
    barsFailure = nil
    clearDecisions()
    rebuild()
    phase = .loading
    do {
      try await loadDay(url, request: request)
      guard request == latestRequest else { return }
      phase = .loaded
      board = Board(url: url, shownDay: app.shownDay, day: day)
    } catch is CancellationError {
      return
    } catch {
      if request == latestRequest { phase = .failed(ErrorText.text(error)) }
    }
  }

  /// Switch to another symbol of the chosen day.
  func show(symbol: String, from url: URL) async {
    // The last symbol's failure is not this one's; its candles go with the name (`symbol`).
    rangeFailure = nil
    askedSymbol = nil
    self.symbol = symbol
    // The replay goes on with the new symbol on the same day.
    if replay.isOpen, let day = replay.day {
      await playDay(day, from: url)
      return
    }
    do {
      try await loadBars(url)
    } catch is CancellationError {
      return
    } catch {
      if symbol == self.symbol { barsFailure = ErrorText.cause(error) }
    }
  }

  /// The period the chart shows: minutes over one day, or days, weeks, months or quarters; nil
  /// for a range and interval no period reads.
  var period: ChartPeriod? { ChartPeriod(range: range, timeframe: timeframe) }
  /// The minutes per candle chosen last, which the minutes chip shows while a longer period is
  /// chosen (the row reads it upright and on the whole screen).
  private(set) var minutes = ChartRange.oneDay.openingInterval

  /// Show the chart in `period`: its range in its interval (`ChartPeriod`). The candles and any
  /// failure read for the period before belong to that period and are dropped.
  func choose(period: ChartPeriod) {
    guard period != self.period else { return }
    if case .minutes(let chosen) = period { minutes = chosen }
    range = period.range
    rangeChart = nil
    rangeWarmup = nil
    rangeFailure = nil
    if timeframe == period.timeframe { rebuild() } else { timeframe = period.timeframe }
  }

  /// Read the chosen symbol's candles over the chosen range beyond one day (GET /chart), ending on
  /// the chosen day. An answer for a symbol, range, interval or day no longer chosen is dropped.
  func loadRange(_ url: URL) async {
    guard range != .oneDay, let symbol else { return }
    let asked = (range, timeframe)
    let day = pastDay
    do {
      let loaded = try await client(url).chart(symbol: symbol, interval: asked.1, range: asked.0, through: day)
      // The warm-up only shapes the lines' first values: without it the chart still shows.
      var warmup: ChartV1?
      if let longer = asked.0.warmup(for: asked.1) {
        warmup = try? await client(url).chart(symbol: symbol, interval: asked.1, range: longer, through: day)
      }
      guard symbol == self.symbol, asked == (range, timeframe), day == pastDay else { return }
      // Older pages read while scrolling back stay under the fresh newest page.
      let joined = rangeChart.flatMap(loaded.prepending) ?? loaded
      if joined != rangeChart || warmup != rangeWarmup {
        rangeChart = joined
        rangeWarmup = warmup
        rebuild()
      }
      rangeFailure = nil
    } catch is CancellationError {
      return
    } catch {
      guard symbol == self.symbol, asked == (range, timeframe), day == pastDay else { return }
      rangeFailure = ErrorText.cause(error)
    }
  }

  /// Read the page just older than the candles shown (GET /chart with `before`) and put it in
  /// front of them, while the bot serves one; one read at a time. An answer for a symbol, range or
  /// interval no longer chosen is dropped, and a failed read leaves the chart as it was.
  func loadOlder(_ url: URL) async {
    guard range != .oneDay, let symbol, let shown = rangeChart, let before = shown.nextBefore, !readingOlder else {
      return
    }
    readingOlder = true
    defer { readingOlder = false }
    let asked = (range, timeframe)
    guard let older = try? await client(url).chart(symbol: symbol, interval: asked.1, range: asked.0, before: before),
      symbol == self.symbol, asked == (range, timeframe), let current = rangeChart, current.nextBefore == before,
      let joined = current.prepending(older)
    else { return }
    rangeChart = joined
    rebuild()
  }

  /// Whether older candles can be read in front of the shown ones.
  var hasOlder: Bool { range != .oneDay && rangeChart?.nextBefore != nil }

  /// The last read of the days or a day failed, whether or not the board stayed.
  private var unread: Bool {
    if case .failed = phase { return true }
    return missedRead
  }

  /// After the link to the bot comes back: reads at once what a cut left unread (a failed load, or
  /// a day, symbol, range or interval chosen while the link was down), instead of waiting for the
  /// next reload, which a recorded day or a daily range never has.
  func recover(_ url: URL) async {
    if replay.isOpen {
      if case .failed = replay.phase, let day = replay.day { await playDay(day, from: url) }
      return
    }
    if unread {
      await load(url, preferring: symbol)
    } else if !holdsDayBars || (range == .oneDay && series == nil) {
      // Behind a longer period too: the minutes chosen after it are drawn from them.
      await reloadBars(url)
    }
    // The days do not bring a longer range's candles.
    if range != .oneDay, rangeChart == nil || rangeFailure != nil { await loadRange(url) }
  }

  /// When the newest candle closes while the bot's newest minutes draw it (an intraday interval):
  /// the chart counts down to it under the last price. Nil otherwise.
  var formingClosesAt: Date? {
    LiveCandles.formingClose(live: liveMinutes, interval: timeframe, candles: times.realCandles)
  }

  /// Whether the chart takes the bot's newest minutes: today, read from market data (a range, or
  /// the day's market data), never the capture of a recorded day.
  var takesLiveMinutes: Bool { isToday && symbol != nil && (range != .oneDay || dayChart != nil) }

  /// Follows the chosen symbol's newest minutes on the live socket while `takesLiveMinutes`,
  /// until cancelled; without a socket (the demo day) there are none. The minutes read before
  /// it are forgotten when it starts; a read that ends after its follower was cancelled, or that
  /// belongs to an older follower, changes nothing.
  func followLiveMinutes(_ url: URL) async {
    let api = client(url)
    liveFollower += 1
    let follower = liveFollower
    // Minutes read before this follower (another symbol, address or visit) are never drawn over
    // a fresh /chart answer: the follower's first read brings them back.
    took(nil, follower: follower)
    guard takesLiveMinutes, let symbol, let socket = api.liveSocket else { return }
    await socket.follow(liveOwner, { [api] in [api.chartLiveWatch(symbol: symbol)] }, read: { [weak self] in
      let read: ChartLiveResponseV1?
      do {
        read = try await api.chartLive(symbol: symbol)
      } catch {
        // A failed read (the bot has none for the symbol) draws the chart without them.
        read = nil
      }
      guard !Task.isCancelled else { return }
      await self?.took(read, follower: follower)
    })
  }

  /// Forgets the newest minutes when there is no bot to follow them from (no address).
  func forgetLiveMinutes() {
    liveFollower += 1
    took(nil, follower: liveFollower)
  }

  /// The live socket's name for the chart's follower; the second chart has its own, or one would end
  /// the other's.
  @ObservationIgnored private var liveOwner = ChartModel.firstLiveOwner
  /// The name of the screen's own chart, not a text a person reads.
  static let firstLiveOwner = "ios.chart-live"
  /// The name of the second of two charts, not a text a person reads.
  static let secondLiveOwner = "ios.chart-live.second"
  /// Counts the followers started; only the newest one's reads are kept.
  @ObservationIgnored private var liveFollower = 0

  /// A read of the newest minutes by `follower`; nil when there are none.
  private func took(_ read: ChartLiveResponseV1?, follower: Int) {
    guard follower == liveFollower, read != liveMinutes else { return }
    liveMinutes = read
    rebuild()
  }

  /// Reload the chosen symbol's bars; used while today's chart is on screen. A failed reload
  /// keeps the candles already shown.
  func reloadBars(_ url: URL) async {
    try? await loadBars(url)
  }

  /// Starts a load of the days or a day; an answer to an older one is dropped, so a slow answer
  /// for a day no longer chosen never replaces the chosen day's trades, symbols or bars.
  private func begin() -> Int {
    latestRequest += 1
    return latestRequest
  }

  private func loadDay(_ url: URL, request: Int) async throws {
    guard let selectedDay else {
      day = nil
      bars = nil
      rebuild()
      return
    }
    let loaded = try await client(url).day(selectedDay)
    guard request == latestRequest else { return }
    day = loaded
    // The symbol asked for or already shown, else the first chip: an open position, else the
    // symbol traded last.
    let candidates = [askedSymbol, symbol].compactMap { $0 }
    let opened = candidates.first(where: loaded.barSymbols.contains) ?? symbols.first
    // The candles on screen are another symbol's: none are left to keep until its own are read.
    if opened != symbol { board = nil }
    symbol = opened
    let asked = opened.map { BarsRead(url: url, symbol: $0, day: selectedDay) }
    barsRead = nil
    askedSymbol = opened
    do {
      try await loadBars(url)
    } catch where !(error is CancellationError) && (askedSymbol != opened || barsRead == asked) {
      // A symbol was picked meanwhile, this one again or another: it reads its own bars and says its
      // own failure. Or another read (the reload loop) has brought these bars since.
    }
  }

  private func loadBars(_ url: URL) async throws {
    guard let symbol, let selectedDay else {
      bars = nil
      clearDecisions()
      rebuild()
      return
    }
    // Another symbol or day: the last one's decisions must never show under this chart.
    if decisionsFor != DecisionsKey(symbol: symbol, day: selectedDay) { clearDecisions() }
    let asked = dayInterval
    // Where every screen reads a day's bars (`DayBars`): today from market data in the chosen
    // interval, else (a recorded day, or no market data) the bot's capture.
    let read = try await DayBars.read(
      client(url), symbol: symbol, day: selectedDay, today: Container.shared.appModel().today, interval: asked)
    // A slower answer for a symbol or day no longer chosen is dropped, and market data in an interval
    // no longer chosen; the capture is in minutes, which every interval is drawn from.
    guard symbol == self.symbol, selectedDay == self.selectedDay else { return }
    switch read {
    case .marketData(let chart):
      guard asked == dayInterval else { return }
      dayChart = chart
      bars = nil
    case .capture(let captured):
      dayChart = nil
      bars = captured
    }
    barsRead = BarsRead(url: url, symbol: symbol, day: selectedDay)
    barsFailure = nil
    rebuild()
    await loadDecisions(url, symbol: symbol, day: selectedDay)
  }

  /// Whether today's market data was read in another interval than the chosen one: read again.
  var needsTodayRead: Bool { dayChart.map { $0.interval != dayInterval } ?? false }

  /// The interval the day's bars are read in: the chosen one, or while a longer range shows daily
  /// candles (1M, 3M, 1Y) the one Day opens on, so a day read never asks GET /chart for 1d candles
  /// over one day, which it refuses (400).
  private var dayInterval: Timeframe { ChartRange.oneDay.interval(keeping: timeframe) }

  private func clearDecisions() {
    decisions = nil
    decisionsFailure = nil
    decisionsFor = nil
  }

  /// The decisions behind the chart; a failure is shown on their card, never on the chart.
  private func loadDecisions(_ url: URL, symbol: String, day: WireDate) async {
    do {
      let loaded = try await client(url).decisions(symbol: symbol, day: day)
      guard symbol == self.symbol, day == selectedDay else { return }
      decisions = loaded
      decisionsFailure = nil
      decisionsFor = DecisionsKey(symbol: symbol, day: day)
    } catch is CancellationError {
      return
    } catch {
      guard symbol == self.symbol, day == selectedDay else { return }
      decisions = nil
      decisionsFailure = ErrorText.text(error)
      decisionsFor = DecisionsKey(symbol: symbol, day: day)
    }
  }

  /// The day's bars read are the chosen symbol's; false while none are read, or only another's.
  var holdsDayBars: Bool { symbol != nil && (dayChart?.symbol ?? bars?.symbol) == symbol }

  private func rebuild() {
    drawings.show(symbol, timeframe)
    replaySlots = replay.slots(timeframe)
    if replay.isOpen {
      rebuildReplay()
    } else if range == .oneDay {
      guard holdsDayBars else {
        clearSeries()
        return
      }
      // Today from market data in the chosen interval, else the recorded day's capture.
      let real: ChartSeries?
      var warm: WarmChart?
      if let dayChart {
        warm = dayChart.interval == timeframe ? WarmChart(chart: dayChart, warmup: nil, live: liveMinutes) : nil
        real = warm?.series
      } else {
        real = bars.map { ChartSeries(bars: $0.bars, timeframe: timeframe) }
      }
      guard let real else {
        clearSeries()
        return
      }
      let drawn = real.gapless()
      series = drawn
      atr = warm?.atr ?? bars.map { ChartSeries.atr(bars: $0.bars, timeframe: timeframe) } ?? []
      studies = warm?.studies ?? CandleStudies(candles: real.candles)
      times = ChartTimes(real: real, drawn: drawn, range: .oneDay, today: dayChart != nil ? todaySession : nil,
        afterSlots: dayChart?.previousAfterCandles)
    } else if let rangeChart, rangeChart.symbol == symbol, rangeChart.range == range, rangeChart.interval == timeframe {
      // On a recorded day the range ends on that day, not today.
      let warm = WarmChart(
        chart: rangeChart, warmup: rangeWarmup, through: pastDay, live: isToday ? liveMinutes : nil)
      let drawn = warm.series.gapless()
      series = drawn
      atr = warm.atr
      studies = warm.studies
      times = ChartTimes(real: warm.series, drawn: drawn, range: range)
    } else {
      clearSeries()
    }
  }

  /// The candles closed by the replay's minute, with the lines they alone give.
  private func rebuildReplay() {
    guard replay.symbol == symbol, let bars = replay.frame?.bars else {
      clearSeries()
      return
    }
    let real = ChartSeries(bars: bars, timeframe: timeframe)
    let drawn = real.gapless()
    series = drawn
    atr = ChartSeries.atr(bars: bars, timeframe: timeframe)
    studies = CandleStudies(candles: real.candles)
    times = ChartTimes(real: real, drawn: drawn, range: .oneDay)
  }

  private func clearSeries() {
    series = nil
    atr = []
    times = .day
    studies = CandleStudies(candles: [])
  }
}

/// Real times of the drawn candles, which sit back to back on every range (no overnight,
/// weekend or holiday gap, no hole for a minute without trades; mockup v113), so the readout, the
/// axis and the marks look their real times up here.
struct ChartTimes: Equatable {
  /// Nothing drawn yet.
  static let day = ChartTimes(range: .oneDay, timeframe: .m1, real: [:], marks: [])

  let range: ChartRange
  let timeframe: Timeframe
  /// Real opening time of each drawn candle, by its drawn start.
  let real: [Date: Date]
  /// The candles at their real times, index for index with the drawn ones.
  let realCandles: [Candle]
  /// Where a real time (a trade, the position's entry) is drawn.
  let clock: GaplessClock
  /// Day and 5D: the parts of the day (bands, boundaries, the time axis), with the rest of today
  /// reserved on today's Day chart; nil for daily, weekly and monthly candles.
  let sessions: SessionAxis?
  /// The extended close a Day axis ends on: today's from the calendar, else the last candle's end.
  let extendedClose: Date?
  /// Drawn start of the first candle.
  let origin: Date?
  /// Axis labels where a week, month or quarter begins, at drawn times (a month or longer).
  let marks: [ChartAxisLabel]

  private init(range: ChartRange, timeframe: Timeframe, real: [Date: Date], marks: [ChartAxisLabel]) {
    self.range = range
    self.timeframe = timeframe
    self.real = real
    self.marks = marks
    realCandles = []
    clock = GaplessClock(candles: [], length: timeframe.seconds)
    sessions = nil
    extendedClose = nil
    origin = nil
  }

  /// `drawn` is `real.gapless()`: the same candles, index for index. `today`: the calendar's
  /// session on today's Day chart, whose rest is reserved (`SessionAxis`), the after-hours as
  /// `afterSlots` slots when the bot said how many the session before had.
  init(real: ChartSeries, drawn: ChartSeries, range: ChartRange, today: SessionSpan? = nil, afterSlots: Int? = nil) {
    let starts = real.candles.map(\.start)
    self.range = range
    timeframe = real.timeframe
    self.real = Dictionary(zip(drawn.candles.map(\.start), starts), uniquingKeysWith: { first, _ in first })
    realCandles = real.candles
    clock = GaplessClock(real: real)
    origin = drawn.candles.first?.start
    let intraday = real.timeframe.isIntraday
    sessions = intraday
      ? SessionAxis(candles: real.candles, timeframe: real.timeframe, today: today, afterSlots: afterSlots) : nil
    extendedClose = intraday ? (today?.end ?? real.candles.last?.end) : nil
    guard !intraday else {
      marks = []
      return
    }
    let labels = ChartAxis.labels(starts, range: range, timeframe: real.timeframe)
    marks = labels.indices
      .filter { drawn.candles.indices.contains($0) }
      .map { index in
        let start = starts[index]
        let january = WireDate.newYork.component(.month, from: start) == 1
        let yearStart = january && (labels.period == .month || labels.period == .quarter)
        return ChartAxisLabel(
          time: drawn.candles[index].start, text: Self.axisText(start, period: labels.period, range: range),
          major: yearStart)
      }
  }

  /// Where a real time is drawn; nil before the first candle.
  func drawn(_ time: Date) -> Date? { clock.drawn(time) }

  /// The drawn start of slot `slot`: a candle's, or a reserved one's after the last candle.
  func slotTime(_ slot: Int) -> Date? {
    origin.map { $0.addingTimeInterval(Double(slot) * timeframe.seconds) }
  }

  /// Where the drawn time axis ends, after today's reserved slots; nil without them.
  var reservedEnd: Date? {
    guard let sessions, sessions.slots > sessions.candleSlots else { return nil }
    return slotTime(sessions.slots)
  }

  /// The candle's time in the readout and under the crosshair: "14:05" on one day, "Fri 13
  /// 14:05" over five days, "Fri, Nov 13" for a daily candle, the week's Monday for a weekly
  /// one, "Nov 2026" for a monthly one.
  func text(_ drawnStart: Date) -> String {
    let start = real[drawnStart] ?? drawnStart
    switch timeframe {
    case .d1: return start.formatted(ChartFormat.day)
    case .w1: return start.formatted(ChartFormat.monthDay)
    case .mo1, .q1: return start.formatted(ChartFormat.monthYear)
    default:
      let time = start.formatted(ChartFormat.time)
      let text = range == .oneDay ? time : [start.formatted(ChartFormat.sessionDay), time].joined(separator: ChartFormat.space)
      // "19:50 · after" (mockup v113).
      let part: LocalizedStringResource? =
        switch realCandles.first(where: { $0.start == start })?.session {
        case .pre: ChartSessionWords.preShort
        case .after: ChartSessionWords.afterShort
        case .regular, nil: nil
        }
      return part.map { [text, String(localized: $0)].joined(separator: ChartFormat.separator) } ?? text
    }
  }

  /// "Fri 13" for a session over five days, "Nov 9" for a week or a day of a longer range,
  /// "Nov" for a month or quarter ("2026" in January).
  private static func axisText(_ start: Date, period: ChartAxis.Period, range: ChartRange) -> String {
    switch period {
    case .day where range == .fiveDays: return start.formatted(ChartFormat.sessionDay)
    case .day, .week: return start.formatted(ChartFormat.monthDay)
    case .month, .quarter:
      let january = WireDate.newYork.component(.month, from: start) == 1
      return start.formatted(january ? ChartFormat.year : ChartFormat.month)
    }
  }

}

/// A labelled time on the time axis.
struct ChartAxisLabel: Equatable, Identifiable {
  let time: Date
  let text: String
  /// Where a year begins: kept over a month label it would collide with.
  var major = false
  /// A session, its end or a day's name on a Day or 5D axis, drawn stronger than a round time.
  var strong = false
  /// How a session axis's label hangs from its time; nil: inward near either end.
  var anchor: ChartAxis.Anchor?
  /// How far a session axis's label sits from where Charts hangs it, in points.
  var offset: CGFloat = 0
  var id: Date { time }
}
