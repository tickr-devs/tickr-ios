import Foundation
import Observation
import TickrKit

/// Candles and strategy decisions of the symbol the Chart screen shows, read from the bot's local
/// API: today's session and the longer ranges from market data (GET /chart, every session), a
/// recorded day from the bot's capture (GET /bars). The reads fail independently: a missing
/// decision list never hides the candles.
@MainActor @Observable
final class ChartModel {
  /// The last bars read for the shown symbol and a recorded day (the bot's capture).
  private(set) var bars: BarsV1?
  /// Today's session of the shown symbol from market data (GET /chart, 1d): pre-market, regular
  /// session and after-hours.
  private(set) var dayChart: ChartV1?
  /// The last candles read for the shown symbol over a range beyond one day.
  private(set) var rangeChart: ChartV1?
  /// A longer read in the same candles whose earlier candles warm the lines and studies up
  /// (`ChartRange.warmup`); nil when the range has none or that read failed.
  private(set) var rangeWarmup: ChartV1?
  /// The bot's newest minutes of the shown symbol (GET /chart/live) while the live day is shown,
  /// drawn over the last candles of market data; nil otherwise or while the bot has none to give.
  private(set) var liveMinutes: ChartLiveResponseV1?
  /// Why the last read failed, if it did: a refusal's cause alone, in the person's language.
  private(set) var error: String?
  /// A read is in flight.
  private(set) var loading = false
  /// The last decisions read for the shown symbol and day.
  private(set) var decisions: DecisionsV1?
  /// Why the last decisions read failed, if it did.
  private(set) var decisionsError: String?
  /// The Chart shows a symbol; without one there are no decisions to ask the bot for.
  var hasSymbol = false
  /// The symbol shown on a bot's day, kept while that day is shown: held here, as the Chart's screen
  /// is built anew when the iPad turns.
  var kept: ChartSymbol?
  /// The replay of a finished day; while it is open the Chart shows its minute instead of the day.
  let replay = ReplaySession()
  /// What the Chart showed when the replay opened, kept with it: the Chart's screen is built anew
  /// each time it comes back.
  struct ReplayGround: Equatable {
    let endpoint: APIClient.Endpoint
    let day: WireDate
  }
  @ObservationIgnored private var replayGround: ReplayGround?
  /// The person's drawings on the shown symbol.
  let drawings = DrawingSession()
  /// The symbols compared with the shown one.
  let comparison = ComparisonSession()
  /// Counts the minutes the replay showed; its plots carry it as their revision.
  @ObservationIgnored private var replayRevision = 0
  /// The replay's last plot, reused while its minute and the timeframe stay the same.
  @ObservationIgnored private var replayedPlot: ChartPlot?

  init(liveOwner: String = ChartModel.liveOwner) {
    owner = liveOwner
    replay.drawn = { [weak self] in
      self?.replayRevision += 1
      self?.replayedPlot = nil
    }
  }

  /// Replays `symbol`'s `day` over what the Chart shows now.
  func openReplay(_ symbol: String, day: WireDate, over ground: ReplayGround) async {
    replayGround = ground
    await replay.open(symbol, day: day, from: Container.shared.apiClient(ground.endpoint))
  }

  /// Closes a replay opened over another day or another bot than the Chart shows now, also when
  /// that changed while another screen was open. Whether a replay is still open.
  func keepsReplay(over ground: ReplayGround) -> Bool {
    if replay.isOpen, replayGround != ground { replay.close() }
    return replay.isOpen
  }

  /// The replayed day's candles closed by the minute shown, in `timeframe`, with the lines they
  /// alone give; nil until the day is read, or while no candle is closed.
  func replayPlot(timeframe: Timeframe) -> ChartPlot? {
    guard let bars = replay.frame?.bars, !bars.isEmpty else { return nil }
    if let replayedPlot, replayedPlot.timeframe == timeframe { return replayedPlot }
    let plot = ChartPlot(bars: bars, timeframe: timeframe, replaySlots: replay.slots(timeframe), revision: replayRevision)
    replayedPlot = plot
    return plot
  }

  /// Counts the reads that brought different bars; a plot built from an older count is stale.
  @ObservationIgnored private(set) var revision = 0
  /// The last plot built, reused while the bars and the timeframe stay the same.
  @ObservationIgnored private var cachedPlot: ChartPlot?
  /// The recorded day `cachedPlot` ends on.
  @ObservationIgnored private var cachedThrough: WireDate?

  /// Candles, lines and ATR of the shown day's bars in `timeframe`, or over `range` of the
  /// candles read from GET /chart; nil while there are none. Built once per new read, range or
  /// timeframe; every redraw in between reuses it. `through`: the recorded day a range beyond one
  /// day ends on (market data always reaches today); nil on today.
  func plot(
    timeframe: Timeframe, range: ChartRange = .oneDay, today: SessionSpan? = nil, through: WireDate? = nil
  ) -> ChartPlot? {
    if let cachedPlot, cachedPlot.revision == revision, cachedPlot.timeframe == timeframe, cachedPlot.range == range,
      cachedPlot.today == (range == .oneDay && dayChart != nil ? today : nil), cachedThrough == through {
      return cachedPlot
    }
    let plot: ChartPlot
    if range == .oneDay, let dayChart {
      guard dayChart.interval == timeframe, !dayChart.bars.isEmpty else { return nil }
      plot = ChartPlot(chart: dayChart, today: today, live: liveMinutes, revision: revision)
    } else if range == .oneDay {
      guard let bars, !bars.bars.isEmpty else { return nil }
      plot = ChartPlot(bars: bars.bars, timeframe: timeframe, revision: revision)
    } else {
      guard let rangeChart, rangeChart.range == range, rangeChart.interval == timeframe, !rangeChart.bars.isEmpty else {
        return nil
      }
      plot = ChartPlot(chart: rangeChart, warmup: rangeWarmup, through: through, live: liveMinutes, revision: revision)
    }
    cachedPlot = plot
    cachedThrough = through
    return plot
  }

  /// When the newest candle of `plot` closes while the bot's newest minutes draw it (an intraday
  /// interval): the chart counts down to it under the last price. Nil otherwise.
  func formingClosesAt(_ plot: ChartPlot) -> Date? {
    LiveCandles.formingClose(live: liveMinutes, interval: plot.timeframe, candles: plot.real)
  }

  /// Start of the newest candle read for the shown day: a change is a new candle, the one event
  /// the LIVE pill's dot pulses for (not each read, which brings the same candle most of the time).
  var newestBar: WireTime? { dayChart?.bars.last?.start ?? bars?.bars.last?.start }

  /// Whether the chart may say "Live" while the bot sends fresh prices (`fresh`): only once a bar
  /// of the shown day was read.
  func barsAreLive(_ fresh: Bool) -> Bool { fresh && newestBar != nil }

  /// Whether the candles read last are `symbol`'s: another symbol's never stand under its name.
  func holds(_ symbol: String) -> Bool {
    (dayChart?.symbol ?? bars?.symbol ?? rangeChart?.symbol) == symbol
  }

  /// Whether the last read for `range` in `timeframe` has answered, with candles or without.
  func hasRead(timeframe: Timeframe, range: ChartRange) -> Bool {
    range == .oneDay
      ? bars != nil || dayChart?.interval == timeframe
      : rangeChart.map { $0.range == range && $0.interval == timeframe } ?? false
  }

  /// Why the read for a range beyond one day brought no candles, when the bot said.
  var rangeCause: String? { rangeChart?.causeText }

  /// Reads the candles of `symbol` in `interval` over `range` (GET /chart), ending on the recorded
  /// day `through` (nil: today). A cancelled read changes nothing; a refusal (503 while market data
  /// is off) shows its cause.
  func loadRange(
    endpoint: APIClient.Endpoint, symbol: String, interval: Timeframe, range: ChartRange, through day: WireDate? = nil
  ) async {
    let client = Container.shared.apiClient(endpoint)
    loading = true
    defer { loading = false }
    do {
      let fresh = try await client.chart(symbol: symbol, interval: interval, range: range, through: day)
      // The warm-up only shapes the lines' first values: without it the chart still shows.
      var warmup: ChartV1?
      if let longer = range.warmup(for: interval) {
        warmup = try? await client.chart(symbol: symbol, interval: interval, range: longer, through: day)
      }
      guard !Task.isCancelled else { return }
      // Older pages read while scrolling back stay under the fresh newest page.
      let joined = rangeChart.flatMap(fresh.prepending) ?? fresh
      if joined != rangeChart || warmup != rangeWarmup {
        rangeChart = joined
        rangeWarmup = warmup
        revision += 1
      }
      error = nil
    } catch {
      guard !Task.isCancelled, !(error is CancellationError) else { return }
      self.error = ErrorText.cause(error)
    }
  }

  /// Reads the page of `symbol` just older than the candles shown (GET /chart with `before`) and
  /// puts it in front of them, while the bot serves one; one read at a time. An answer for
  /// another symbol, range or interval is dropped, and a failed read leaves the chart as it was.
  func loadOlder(endpoint: APIClient.Endpoint, symbol: String, interval: Timeframe, range: ChartRange) async {
    guard range != .oneDay, let shown = rangeChart, shown.symbol == symbol, shown.interval == interval,
      shown.range == range, let before = shown.nextBefore, !readingOlder
    else { return }
    readingOlder = true
    defer { readingOlder = false }
    let client = Container.shared.apiClient(endpoint)
    guard let older = try? await client.chart(symbol: symbol, interval: interval, range: range, before: before),
      !Task.isCancelled, let current = rangeChart, current.nextBefore == before, let joined = current.prepending(older)
    else { return }
    rangeChart = joined
    revision += 1
  }

  /// Whether older candles of the range can be read in front of the shown ones.
  var hasOlder: Bool { rangeChart?.nextBefore != nil }

  /// An older page is being read (`loadOlder`).
  @ObservationIgnored private var readingOlder = false

  /// Reads today's session of `symbol` in `interval` where every screen reads it (`DayBars`):
  /// market data (GET /chart, 1d, every session), or the bot's capture while market data is
  /// unavailable or the latest session is not `day` yet.
  func loadToday(endpoint: APIClient.Endpoint, symbol: String, interval: Timeframe, day: WireDate) async {
    let client = Container.shared.apiClient(endpoint)
    loading = true
    defer { loading = false }
    do {
      let fresh = try await DayBars.read(client, symbol: symbol, day: day, today: day, interval: interval)
      guard !Task.isCancelled else { return }
      let (chart, captured): (ChartV1?, BarsV1?) =
        switch fresh {
        case .marketData(let chart): (chart, nil)
        case .capture(let captured): (nil, captured)
        }
      if chart != dayChart || captured != bars {
        dayChart = chart
        bars = captured
        revision += 1
      }
      error = nil
    } catch {
      guard !Task.isCancelled, !(error is CancellationError) else { return }
      self.error = ErrorText.cause(error)
    }
  }

  /// Reads the M1 bars of `symbol` on `day` from the API at `endpoint` (the bot's capture). A
  /// cancelled read changes nothing.
  func load(endpoint: APIClient.Endpoint, symbol: String, day: WireDate) async {
    let client = Container.shared.apiClient(endpoint)
    loading = true
    defer { loading = false }
    do {
      let fresh = try await client.bars(symbol: symbol, day: day)
      guard !Task.isCancelled else { return }
      // A live chart reads every few seconds; unchanged bars must not redraw it.
      if fresh != bars {
        bars = fresh
        revision += 1
      }
      error = nil
    } catch {
      guard !Task.isCancelled, !(error is CancellationError) else { return }
      self.error = ErrorText.cause(error)
    }
  }

  /// Reads the strategy decisions on `symbol` on `day`. A failed read clears the earlier answer,
  /// so the inspector never shows an old list as current; a cancelled read changes nothing.
  func loadDecisions(endpoint: APIClient.Endpoint, symbol: String, day: WireDate) async {
    let client = Container.shared.apiClient(endpoint)
    do {
      let fresh = try await client.decisions(symbol: symbol, day: day)
      guard !Task.isCancelled else { return }
      if fresh != decisions { decisions = fresh }
      decisionsError = nil
    } catch {
      guard !Task.isCancelled, !(error is CancellationError) else { return }
      decisions = nil
      decisionsError = ErrorText.text(error)
    }
  }

  /// Follows `symbol`'s newest minutes on the live socket until cancelled; without a socket (the
  /// demo day) there are none. The minutes read before it are forgotten when it starts; a read
  /// that ends after its follower was cancelled, or that belongs to an older follower, changes
  /// nothing. A failed read (the bot has none for the symbol) draws the chart without them.
  func followLiveMinutes(endpoint: APIClient.Endpoint, symbol: String) async {
    let client = Container.shared.apiClient(endpoint)
    liveFollower += 1
    let follower = liveFollower
    // Minutes read before this follower (another symbol, address or visit) are never drawn over
    // a fresh /chart answer: the follower's first read brings them back.
    took(nil, follower: follower)
    guard let socket = client.liveSocket else { return }
    await socket.follow(owner, { [client] in [client.chartLiveWatch(symbol: symbol)] }, read: { [weak self] in
      let read: ChartLiveResponseV1?
      do {
        read = try await client.chartLive(symbol: symbol)
      } catch {
        read = nil
      }
      guard !Task.isCancelled else { return }
      await self?.took(read, follower: follower)
    })
  }

  /// Forgets the newest minutes when the chart stops following them (it left the live day): a
  /// later return must not draw old minutes over a fresh read.
  func forgetLiveMinutes() {
    liveFollower += 1
    took(nil, follower: liveFollower)
  }

  /// The live socket's name for the chart's follower; the second chart has its own, or one would end
  /// the other's.
  @ObservationIgnored private let owner: String
  /// The name of the screen's own chart, not a text a person reads.
  static let liveOwner = "mac.chart-live"
  /// The name of the second of two charts, not a text a person reads.
  static let secondLiveOwner = "mac.chart-live.second"
  /// Counts the followers started; only the newest one's reads are kept.
  @ObservationIgnored private var liveFollower = 0

  private func took(_ read: ChartLiveResponseV1?, follower: Int) {
    guard follower == liveFollower, read != liveMinutes else { return }
    liveMinutes = read
    revision += 1
  }

  /// Forgets the shown bars, candles and decisions when the symbol, day or range changes. The
  /// newest minutes are the follower's (`followLiveMinutes`, `forgetLiveMinutes`).
  func clear() {
    bars = nil
    dayChart = nil
    rangeChart = nil
    rangeWarmup = nil
    revision += 1
    cachedPlot = nil
    error = nil
    decisions = nil
    decisionsError = nil
  }
}

/// What a chart's candles are read of.
struct ChartReading: Equatable {
  let endpoint: APIClient.Endpoint
  let symbol: String?
  let day: WireDate
  let live: Bool
  let range: ChartRange
  let interval: Timeframe

  /// The recorded day a range beyond one day ends on; nil on today.
  var through: WireDate? { live ? nil : day }
}

extension ChartModel {
  /// Reads the candles of `reading`, again and again while they still change, until cancelled.
  func keepReading(_ reading: ChartReading) async {
    guard let symbol = reading.symbol else { return }
    let endpoint = reading.endpoint, day = reading.day, live = reading.live, interval = reading.interval
    guard reading.range == .oneDay else {
      // Market data over several sessions or months, ending on the shown day: only today's intraday
      // candles (five sessions) still change.
      repeat {
        await loadRange(
          endpoint: endpoint, symbol: symbol, interval: interval, range: reading.range, through: reading.through)
        guard live, interval.isIntraday else { return }
        try? await Task.sleep(for: .seconds(Pace.chartSeconds))
      } while !Task.isCancelled
      return
    }
    repeat {
      // Today's session from market data, every session of it; a recorded day from the capture.
      if live {
        await loadToday(endpoint: endpoint, symbol: symbol, interval: interval, day: day)
      } else {
        await load(endpoint: endpoint, symbol: symbol, day: day)
      }
      await loadDecisions(endpoint: endpoint, symbol: symbol, day: day)
      guard live else { return }
      // Market data is read at the chart's own pace (the bot keeps it a while); the capture's at
      // the bars' pace.
      try? await Task.sleep(for: .seconds(dayChart != nil ? Pace.chartSeconds : Pace.barsSeconds))
    } while !Task.isCancelled
  }

  /// Reads the page before the first candle when the zoomed `window` is within one screen of it.
  /// Returns how far the shown candles moved (their drawn times move when older ones come in
  /// front); nil while nothing was read.
  func readOlder(_ reading: ChartReading, shown plot: ChartPlot?, in window: Viewport) async -> TimeInterval? {
    guard reading.range != .oneDay, hasOlder, let symbol = reading.symbol, let plot, let position = window.position,
      let shown = window.shown(total: plot.candles.count), let first = plot.candles.first,
      position <= first.start.addingTimeInterval(shown * plot.timeframe.seconds)
    else { return nil }
    let before = plot.series
    await loadOlder(endpoint: reading.endpoint, symbol: symbol, interval: reading.interval, range: reading.range)
    guard let after = self.plot(timeframe: reading.interval, range: reading.range, through: reading.through) else { return nil }
    return ChartPaging.shift(after.series, after: before)
  }
}
