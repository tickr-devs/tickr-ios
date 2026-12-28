import SwiftUI
import TickrDesign
import TickrKit

/// Chart screen: the symbol with its last price and the pointed candle's values on top, the period
/// row, the chart type and the chart tools under it, then the candles of the shown day (or a
/// longer range) with the bot's lines, its trades and the open position's entry and stop, in a
/// card. Beside it, the rail: the symbols to pick from, what the strategy decided at the pointed
/// candle, and the open position. Live days refresh as new M1 bars arrive.
struct ChartView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(AppModel.self) private var model
  @Environment(ChartModel.self) private var chart
  @State private var viewport = Viewport.opening
  /// The candle under the pointer: the chart, the header's readout and the explain card share it.
  @State private var pointer = ChartPointer()
  /// How many times the link came back over a failed chart read (`LoadKey.recoveries`).
  @State private var recoveries = 0
  @AppStorage(Keys.symbol) private var picked = ""
  @State private var places = Container.shared.openPlaces()
  @AppStorage(Keys.timeframe) private var timeframe: Timeframe = ChartRange.oneDay.openingInterval
  @AppStorage(Keys.range) private var range: ChartRange = .oneDay
  /// The minutes chip's last choice, kept while a longer period is shown.
  @AppStorage(Keys.minutes) private var minutes: Timeframe = ChartRange.oneDay.openingInterval
  @AppStorage(Keys.vwap) private var showVWAP = true
  @AppStorage(Keys.fastEMA) private var showFastEMA = true
  @AppStorage(Keys.slowEMA) private var showSlowEMA = true
  @AppStorage(Keys.volume) private var showVolume = true
  @AppStorage(Keys.atr) private var showATR = false
  @AppStorage(Keys.style) private var kind: ChartKind = .candles
  /// The chart-type choice is open.
  @State private var showsKinds = false
  @AppStorage(Keys.movingAverages) private var showMovingAverages = false
  @AppStorage(Keys.bollinger) private var showBollinger = false
  @AppStorage(Keys.macd) private var showMACD = false
  @AppStorage(Keys.rsi) private var showRSI = true
  @AppStorage(Keys.stochastic) private var showStochastic = false
  @AppStorage(Keys.obv) private var showOBV = false
  @AppStorage(Keys.marks) private var showMarks = true
  @AppStorage(Keys.orderLines) private var showOrderLines = true
  @AppStorage(Keys.extremes) private var showExtremes = true
  /// The minutes popover is open.
  @State private var showsMinutes = false
  /// The chart tools are open.
  @State private var showsTools = false
  @AppStorage(Keys.decisions) private var showDecisions = true
  /// The window before the replay, which it goes back to.
  @State private var viewportBefore = Viewport.opening
  /// The other of two charts, while it is open.
  @State private var second = Container.shared.secondChart()
  /// The second chart's symbols are open.
  @State private var choosesSecond = false

  typealias Keys = ChartKeys

  /// Height of the separators between chip groups, in points.
  static let separatorHeight: CGFloat = 20

  /// Settings keys of the study panes under the price pane (`CandleChart`'s `PaneStack`).
  static let paneKeys = [Keys.volume, Keys.atr, Keys.rsi, Keys.macd, Keys.stochastic, Keys.obv]
  /// Rows of controls the window's least height holds: the period chips, then the chart type,
  /// the tools, zoom and the rail on a second row (the controls' narrow form).
  static let leastControlRows = 2
  /// Height of the history scroller's small slider, in points: AppKit's small slider, read with
  /// Accessibility (2026-11-16).
  static let scrollerHeight: CGFloat = 14
  /// Parts of the chart column, stacked `m` apart: the header, the controls, the chart's card and
  /// the history scroller.
  static let columnParts = 4

  /// Least height of the Chart screen, in points: with every study pane on, the panes at their
  /// least (`PaneStack`: the price pane at `Tokens.Chart.priceMinHeight`) and the history scroller stays
  /// in the window. The screen's padding, the header (the 24-point symbol's line, or the
  /// readout's two lines beside it where they are taller), the
  /// controls (`leastControlRows` rows of chips, a chip being one label line with its padding), the
  /// chart's card (its padding around the panes) and the scroller, `m` apart (`columnParts`).
  static var leastHeight: CGFloat {
    let symbolFont = PlatformFont.monospacedSystemFont(ofSize: Tokens.Typography.metricSize, weight: .bold)
    let readoutFont = PlatformFont.monospacedSystemFont(ofSize: Tokens.Typography.annotationSize, weight: .regular)
    let symbol = TextMeasure.lineHeight(symbolFont)
    // The readout beside the symbol takes two lines where one does not fit (`ChartReadout`), its
    // first on the symbol's baseline: the second hangs below it by a whole line and a descent.
    let belowBaseline = TextMeasure.lineHeight(readoutFont) - readoutFont.descender
    let header = max(symbol, symbolFont.ascender + belowBaseline)
    let label = PlatformFont.monospacedSystemFont(ofSize: Tokens.Typography.labelSize, weight: .semibold)
    let edges = CardArrangement.paddedEdges
    let chip = TextMeasure.lineHeight(label) + (Tokens.Space.xs + Tokens.Space.xxs) * edges
    let rows = CGFloat(leastControlRows)
    let controls = chip * rows + Tokens.Space.s * (rows - 1)
    let panes = PaneStack.height(available: 0, studies: paneKeys.count)
    let card = panes + Tokens.Space.s * edges
    let gaps = Tokens.Space.m * CGFloat(columnParts - 1)
    return Tokens.Space.l * edges + header + controls + card + scrollerHeight + gaps
  }
  /// Key equivalent of the rail (with ⌥⌘), as for inspectors in Apple's apps.
  static let decisionsKey: KeyEquivalent = "i"
  /// Accessibility id of the rail's toggle, for the UI tests.
  static let decisionsToggleID = "chart-decisions"
  /// SF Symbols of the chip-row buttons.
  static let zoomOutSymbol = "minus"
  static let zoomInSymbol = "plus"
  static let fitSymbol = "arrow.up.left.and.arrow.down.right"
  static let railSymbol = "sidebar.trailing"
  static let menuSymbol = "chevron.down"
  static let toolsSymbol = "slider.horizontal.3"

  /// What a read depends on: a change starts a new read, and another reading forgets the old bars
  /// (`ChartModel.begin`).
  private struct LoadKey: Equatable {
    let reading: ChartReading
    /// Counts the link's returns that found a failed read: each one loads the chart again.
    let recoveries: Int
  }

  /// What the day's candles are read of.
  private var reading: ChartReading {
    ChartReading(endpoint: model.endpoint, symbol: daySymbol, day: model.shownDay, live: model.isLive, range: range,
      interval: dayInterval)
  }

  @Environment(\.fullChart) private var fullChart
  @Environment(\.windowButtonsWidth) private var windowButtonsWidth
  /// The whole-screen chart's side column is open (the iPhone's `ChartTab` keeps the same key).
  @AppStorage(Keys.fullSide) private var fullSide = true
  /// The whole-screen chart's symbols are open.
  @State private var choosesSymbol = false

  /// The period row, the chart type, the zoom and the scroller act on the second of two charts.
  private var secondActive: Bool { second.isOpen && second.isActive }

  /// The chart fills the whole screen.
  private var full: Bool { fullChart?.wrappedValue == true }

  var body: some View {
    // One container for both, so the reads and the zoom outlive the change.
    ZStack(alignment: .top) {
      if full { fullScreen } else { screen }
    }
    // A range and interval kept from before the period row (five days, a year of weeks) show as
    // the minutes chip's choice instead.
    .onAppear {
      if period == nil { choose(.minutes(shownMinutes)) }
      // Folding or unfolding a Duo keeps the period (`OpenPlaces`).
      if let kept = places.chartOpens(with: period), kept != period { choose(kept) }
    }
    .onChange(of: period) { _, shown in places.chartShows(shown) }
    // Back from a cut: a chart whose read failed while the link was down is read again at once
    // (a recorded day or a daily range has no next reload of its own).
    .onChange(of: model.connectionState.failure == nil) { _, up in
      if up, chart.error != nil { recoveries += 1 }
      if up, case .failed = chart.replay.phase { replayAgain() }
    }
    .task(id: LoadKey(reading: reading, recoveries: recoveries)) { await keepLoading() }
    // The replay's clock runs while the chart is on screen.
    .task(id: chart.replay.pace) { await chart.replay.run() }
    .task(id: compared) { await chart.comparison.follow(compared, from: Container.shared.apiClient(model.endpoint)) }
    .onChange(of: DrawnKey(symbol: symbol, interval: interval), initial: true) { _, shown in
      chart.drawings.show(shown.symbol, shown.interval)
      chart.comparison.show(shown.symbol)
    }
    // Another day or another bot chosen, here or while another screen was open: the replay was of
    // the one before. A replay that goes on after another screen takes its own window again.
    .onChange(of: replayGround, initial: true) { old, new in
      guard replayed else { return }
      if !chart.keepsReplay(over: new) { reopen(viewportBefore) } else if old == new { reopen(Viewport.replay) }
    }
    // The bot's newest minutes over the live day's market data (every range reaches today).
    .task(id: LiveMinutesKey(endpoint: model.endpoint, symbol: daySymbol, live: model.isLive)) {
      guard model.isLive, let daySymbol else {
        chart.forgetLiveMinutes()
        return
      }
      await chart.followLiveMinutes(endpoint: model.endpoint, symbol: daySymbol)
    }
    // One tool at a time.
    .onChange(of: chart.comparison.isOpen) { _, compares in
      if compares { second.close() }
    }
    // Scrolled back to within a screen of the first candle while zoomed in: the page before it is
    // read and put in front, beyond one day.
    .onChange(of: viewport.position) { readOlderNearStart() }
    // Kept once the day and its positions are read: before that the first symbol is a guess.
    .onChange(of: settled, initial: true) { _, new in
      if let new { chart.kept = new }
    }
    // The screen has no text field of its own: the iPad's keyboard comes from the search of the
    // symbol menu (`SymbolMenu`, a `ChoiceSheet` over the chart).
    .keepsSizeUnderKeyboard()
    #if os(iOS)
    .toolbarVisibility(full ? .hidden : .automatic, for: .navigationBar)
    #endif
  }

  /// The chart on the whole screen: one line on top, the chart beside its side column, and the
  /// period row under them.
  private var fullScreen: some View {
    VStack(spacing: Tokens.Space.s) {
      FullChartBar(
        symbol: symbol, stats: FullChartStats(candles: plot?.candles ?? [], previousClose: previousClose, quote: quote),
        choosing: $choosesSymbol, close: { fullChart?.wrappedValue = false },
        quote: { fullQuote },
        symbols: { popover in
          FullChartSymbolList(symbols: symbols, selected: symbol,
            open: replayed ? [] : Set(model.positionSymbols), popover: popover, pick: { pick($0) },
            close: { choosesSymbol = false })
        },
        status: {
          HStack(spacing: Tokens.Space.s) {
            // The bar that shows the link's state is away.
            ConnectionStatus()
            // Nothing on screen is live while no candle is drawn.
            if barsAreLive, plot != nil {
              FullChartLive(event: chart.newestBar, botClockOffset: model.botClockOffset)
            }
            replayDay
          }
        })
        // In a window the system's window buttons stand in this corner once the bar is away.
        .padding(.leading, max(windowButtonsWidth - Tokens.Space.l, .zero))
      FullChartRule()
      HStack(spacing: .zero) {
        charts
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
          .clipped()
        // Two charts take the whole width.
        if !second.isOpen {
          FullChartSide(quote: quote, holding: holding,
            trades: trades, today: isLive, replayed: chart.replay.player?.minute, open: fullSide) {
            fullSide.toggle()
          }
        }
      }
      FullChartRule()
      controls
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.s)
    .background { Palette.surface.ignoresSafeArea() }
  }

  /// The price and its change (`ChartChange`) under the symbol, in the change's colour; as skeleton
  /// while the bars load.
  private var fullQuote: some View {
    let price = plot?.candles.last.map { livePrice ?? $0.close }
    let change = price.flatMap { self.change($0)?.fraction }
    return HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      Text(verbatim: Money.price(price ?? SkeletonSample.price))
        .font(Tokens.Typography.calloutMono.bold())
        .skeleton(price == nil, .value)
      if let change {
        Text(verbatim: Percent.signed(fraction: change))
          .font(Tokens.Typography.captionMono)
      }
    }
    .foregroundStyle(change.map { Palette.result($0) } ?? Palette.textPrimary)
  }

  /// "Live" claims fresh bars, on the usual screen and the whole one: never while a read failed,
  /// the link to the bot is down, or the bot is stopped, silent or has no status, with or without
  /// a position open; nor before the first bar was read.
  private var barsAreLive: Bool {
    chart.barsAreLive(isLive && showsDay && model.fetchError == nil && model.connectionState.failure == nil
      && !model.pricesStand)
  }

  /// The open position on the shown symbol; in a replay what the bot held at its minute.
  private var holding: ChartHolding? {
    if replayed { return chart.replay.frame?.position.map { ChartHolding($0) } }
    return model.positions.first { $0.id == symbol }.map { ChartHolding($0.position, in: model.status) }
  }

  /// The shown symbol's live bid and ask while the live day is shown.
  private var quote: LivePrice? {
    guard isLive, let symbol else { return nil }
    return model.livePrice(symbol)
  }

  /// The shown symbol's previous close while the chart shows the live day.
  private var previousClose: Decimal? {
    guard isLive, showsDay, let symbol else { return nil }
    return DayChange.previousClose(symbol, flow: model.flow)
  }

  /// The chart with its header, controls and history scroller, and the rail beside it.
  private var screen: some View {
    // The rail as a fixed-width pane beside the chart, not an `.inspector` split: on macOS 27
    // every split-view form (nested in the screen, or a column of the window) let the columns'
    // least sizes and safe areas resize each other inside AppKit's layout pass until it threw
    // ("needs another Update Constraints in Window pass").
    HStack(alignment: .top, spacing: Tokens.Space.l) {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        header
        controls
        charts
          .padding(second.isOpen ? .zero : Tokens.Space.s)
          // A chart, its skeleton and a note in its place are all exactly as tall as its panes
          // (`PaneStack`), so nothing under the card moves between them.
          .frame(maxWidth: .infinity, alignment: .top)
          .background(Palette.surfaceSunken, in: .rect(cornerRadius: Tokens.Radius.card))
          // Nothing the chart draws (crosshair, tags) reaches past its card.
          .clipShape(.rect(cornerRadius: Tokens.Radius.card))
          .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.card)
              .strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin))
        // A replay has its own bar of the day; the scroller keeps its room.
        historyScroller
          .opacity(replayed ? 0 : 1)
          .allowsHitTesting(!replayed)
          .accessibilityHidden(replayed)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      // Two charts take the whole width.
      if showDecisions, !second.isOpen {
        rail
          .frame(width: ChartRail.width)
          .frame(maxHeight: .infinity, alignment: .top)
          .transition(.moving(from: .trailing, reduceMotion: reduceMotion))
      }
    }
    .padding(Tokens.Space.l)
    .animation(Tokens.Motion.standard, value: showDecisions)
  }

  /// The symbols, what the strategy decided and the open position; in a replay what the bot held
  /// and had done by its minute.
  @ViewBuilder private var rail: some View {
    if replayed {
      ReplayRail(session: chart.replay) { pick($0) }
    } else {
      ChartRail(
        symbol: symbol, symbols: symbols, pick: { pick($0) }, plot: showsDay ? plot : nil, pointer: pointer,
        decisions: chart.decisions, error: chart.decisionsError, showsDay: showsDay,
        position: model.positions.first { $0.id == symbol })
    }
  }

  /// Reads the page before the first candle when the zoomed window is within one screen of it,
  /// then moves the window with the candles it showed.
  private func readOlderNearStart() {
    guard !showsDay else { return }
    let reading = self.reading, plot = self.plot, window = viewport
    Task {
      guard let shift = await chart.readOlder(reading, shown: plot, in: window) else { return }
      // A replay opened meanwhile: the window it goes back to moves.
      if replayed { viewportBefore.move(by: shift) } else { viewport.move(by: shift) }
    }
  }

  /// What the compared symbols' candles are read of; nil while none is compared or no candle is drawn.
  private var compared: ComparisonSession.Reading? {
    guard let plot else { return nil }
    return chart.comparison.reading(beside: symbol, ComparisonSession.Reading(
      endpoint: model.endpoint, day: model.shownDay, live: isLive, interval: interval, range: range,
      first: plot.real.first?.start, linked: model.connectionState.failure == nil))
  }

  /// The candles drawings belong to.
  private struct DrawnKey: Equatable {
    let symbol: String?
    let interval: Timeframe
  }

  private struct LiveMinutesKey: Hashable {
    let endpoint: APIClient.Endpoint
    let symbol: String?
    let live: Bool
  }

  // MARK: Data

  /// Symbols with something to show: open positions first, then symbols with recorded bars,
  /// then symbols traded on the shown day, then the watched symbols and the screeners'
  /// candidates (the rail lists them).
  private var symbols: [String] {
    if replayed, let record = chart.replay.record { return record.barSymbols }
    let document = model.isLive ? model.todayDocument : model.dayDocument
    let all = model.positionSymbols + (document?.barSymbols ?? []) + model.shownTrades.map(\.symbol)
      + ChartRail.watched(model.watching) + ChartRail.candidates(model.flow).map(\.symbol)
    var seen = Set<String>()
    return all.filter { seen.insert($0).inserted }
  }

  /// The symbol drawn: the replay's, else the day's.
  private var symbol: String? { replayed ? chart.replay.symbol : daySymbol }

  /// The picked symbol, the one already shown on this day, or the first of the day's
  /// (`ChartSymbol.shown`), the sources in `symbols`' order.
  private var daySymbol: String? {
    let document = model.isLive ? model.todayDocument : model.dayDocument
    return ChartSymbol.shown(picked: picked, kept: chart.kept, endpoint: model.endpoint, day: model.shownDay, sources: [
      { model.positionSymbols }, { document?.barSymbols ?? [] }, { model.shownTrades.map(\.symbol) },
      { ChartRail.watched(model.watching) }, { ChartRail.candidates(model.flow).map(\.symbol) },
    ])
  }

  /// The symbol shown, once the day's document, and on the live day the status, are read.
  private var settled: ChartSymbol? {
    ChartSymbol.settled(daySymbol, endpoint: model.endpoint, day: model.shownDay,
      read: model.isLive ? model.todayDocument != nil && model.status != nil : model.dayDocument != nil)
  }

  /// The picked interval while the range offers it, else the one the range opens on.
  private var dayInterval: Timeframe { range.interval(keeping: timeframe) }
  /// The candles drawn: a replay's are the minutes chosen last, whatever period it was opened from.
  private var interval: Timeframe { replayed ? shownMinutes : dayInterval }

  /// Whether the chart shows one day (with its trades and decisions), not a longer range.
  private var showsDay: Bool { replayed || range == .oneDay }

  /// A finished day is played again in the place of the shown one, which is read on meanwhile.
  private var replayed: Bool { chart.replay.isOpen }
  /// The chart follows the live day; never in a replay, which takes nothing live.
  private var isLive: Bool { model.isLive && !replayed }

  /// The bot's closed trades on the shown symbol; in a replay those closed by its minute.
  private var trades: [DayTrade] {
    if replayed { return chart.replay.frame?.closed ?? [] }
    return model.shownTrades.filter { $0.symbol == symbol }
  }

  /// The shown symbol's live bid (GET /quotes) while today is shown, whatever the period; nil
  /// otherwise or without a live quote, and then the last closed candle stands for the price.
  private var livePrice: Double? { replayed ? nil : Self.livePrice(of: symbol, in: model) }

  static func livePrice(of symbol: String?, in model: AppModel) -> Double? {
    guard model.isLive, let symbol, let live = model.livePrice(symbol) else { return nil }
    return NSDecimalNumber(decimal: live.bid).doubleValue
  }

  private func keepLoading() async {
    let anew = chart.begin(reading)
    chart.hasSymbol = daySymbol != nil
    // The replay keeps its own window; the day it goes back to opens anew. Candles kept keep theirs.
    if anew {
      if replayed { viewportBefore = Viewport.opening } else { reopen(Viewport.opening) }
    }
    await chart.keepReading(reading)
  }

  // MARK: Replay

  /// The days that can be replayed, newest first.
  private var replayDays: [DaySummary] { ReplaySession.days(model.days, today: model.today) }

  /// Opens the replay of the shown day when it is over, else of the last finished one; nil while
  /// no finished day is recorded or no symbol is shown.
  private var openReplay: (@MainActor () -> Void)? {
    let days = replayDays
    guard let symbol, let day = days.first(where: { $0.day == model.shownDay }) ?? days.first else { return nil }
    return {
      showsTools = false
      viewportBefore = viewport
      play(symbol, day: day.day)
    }
  }

  /// Opens the drawing tool; nil while there are no candles to draw on or the symbol's drawings cannot be read.
  private var openDrawing: (@MainActor () -> Void)? {
    guard plot != nil, chart.drawings.unreadable == nil else { return nil }
    return {
      showsTools = false
      pointer.unpin()
      chart.comparison.close()
      second.close()
      chart.drawings.open()
    }
  }

  /// Opens the second chart beside this one, or closes it; nil while no symbol is shown.
  private var turnTwo: (@MainActor () -> Void)? {
    guard let symbol else { return nil }
    return {
      showsTools = false
      withAnimation(Tokens.Motion.standard) {
        if second.isOpen {
          second.close()
        } else {
          chart.drawings.close()
          chart.comparison.close()
          second.open(symbol, beside: period)
        }
      }
    }
  }

  private func play(_ symbol: String, day: WireDate) {
    // One tool at a time.
    chart.drawings.close()
    chart.comparison.close()
    second.close()
    reopen(Viewport.replay)
    let ground = replayGround
    Task { await chart.openReplay(symbol, day: day, over: ground) }
  }

  /// The bot and the day the Chart shows, under a replay too.
  private var replayGround: ChartModel.ReplayGround {
    ChartModel.ReplayGround(endpoint: model.endpoint, day: model.shownDay)
  }

  /// Reads the replay's day again after a failed read.
  private func replayAgain() {
    if let symbol = chart.replay.symbol, let day = chart.replay.day { play(symbol, day: day) }
  }

  /// Back to the shown day and period, in the window they were left in.
  private func endReplay() {
    guard replayed else { return }
    chart.replay.close()
    reopen(viewportBefore)
  }

  /// Shows `window` with nothing pointed: the candles under the pointer are others.
  private func reopen(_ window: Viewport) {
    viewport = window
    pointer.unpin()
    pointer.index = nil
  }

  /// Shows another symbol; a replay goes on with it on the same day.
  private func pick(_ symbol: String) {
    picked = symbol
    if let day = chart.replay.day { play(symbol, day: day) }
  }

  /// The replayed day, in the live mark's place: a press chooses another one.
  @ViewBuilder private var replayDay: some View {
    if let day = chart.replay.day {
      ReplayDayButton(day: day, days: replayDays) { chosen in
        if let symbol { play(symbol, day: chosen) }
      }
    }
  }

  /// The replay's controls, or the way out while its day is read or could not be.
  @ViewBuilder private var replayBar: some View {
    let session = chart.replay
    if let player = session.player {
      ReplayBar(player: Binding(get: { session.player ?? player }, set: { session.player = $0 }), wide: true,
        done: endReplay)
    } else {
      ReplayWaitingBar(done: endReplay)
    }
  }

  // MARK: Header

  /// The symbol (a menu of the others), its last price and the day's change, and the pointed
  /// candle's values on the right: on one line on the Mac (the values on two beside the price in
  /// the narrowest window); on an iPad narrower than that line (in portrait) the values take
  /// their own line under the price, never over it.
  private var header: some View {
    #if os(macOS)
    // The window's least height holds the symbol line or the readout's two lines beside it,
    // whichever is taller (`leastHeight`): the readout's gaps tighten, then it wraps.
    oneLineHeader
    #else
    ViewThatFits(in: .horizontal) {
      oneLineHeader
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
          headline
        }
        readout
      }
    }
    #endif
  }

  private var oneLineHeader: some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
      headline
      Spacer(minLength: Tokens.Space.m)
      readout
    }
  }

  /// The symbol menu, its last price and the day's change.
  @ViewBuilder private var headline: some View {
    symbolMenu
    // While the bars load the price, change and readout keep their places and sizes: sample
    // values in the real fonts, drawn as skeleton blocks (`View.skeleton`), so nothing in the
    // header moves when the bars arrive.
    if loadingBars {
      Text(verbatim: Money.price(SkeletonSample.price))
        .font(Tokens.Typography.quote)
        .skeleton(true, .value)
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        Text(verbatim: Percent.signed(fraction: SkeletonSample.change))
          .font(Tokens.Typography.calloutMono)
          .skeleton(true)
        Text(ChartChange.todayWords)
          .font(Tokens.Typography.caption)
          .skeleton(true)
      }
    }
    if !loadingBars, let last = plot?.candles.last {
      // The live bid where the bot's quotes have one, else the last closed candle's close.
      let price = livePrice ?? last.close
      Text(verbatim: Money.price(price))
        .font(Tokens.Typography.quote)
        // Coloured as the change beside it when there is one, so the two never disagree;
        // else by the last candle.
        .foregroundStyle(Palette.result(change(price)?.fraction ?? Money.decimal(price - last.open)))
        .contentTransition(.numericText(value: price))
        .animation(Tokens.Motion.quick, value: price)
    }
    if !loadingBars, let last = plot?.candles.last, let change = change(livePrice ?? last.close) {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        Text(verbatim: Percent.signed(fraction: change.fraction))
          .font(Tokens.Typography.calloutMono)
          .foregroundStyle(Palette.result(change.fraction))
        Text(change.words())
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textTertiary)
      }
      .fixedSize()
      .plainTip(change.period == .today ? L10n.Chart.dayChangeHelp : L10n.Chart.rangeChangeHelp)
    }
    replayDay
  }

  /// The pointed candle's values (`ChartReadout`), or their skeleton while the bars load.
  @ViewBuilder private var readout: some View {
    // Each of two charts has its own over its candles.
    if !second.isOpen {
      if let plot {
        ChartReadout(plot: plot, pointer: pointer)
          .layoutPriority(-1)
      } else if loadingBars {
        ReadoutSkeleton()
      }
    }
  }

  /// Whether the shown symbol's bars are being read (nothing of them is on screen yet).
  private var loadingBars: Bool {
    if replayed { return chart.replay.phase == .loading }
    guard let symbol, plot == nil, chart.error == nil else { return false }
    return chart.loading || !chart.holds(symbol) || !chart.hasRead(timeframe: interval, range: range)
  }

  /// The change beside the price and the time it covers (`ChartChange`).
  private func change(_ price: Double) -> ChartChange? {
    plot?.candles.first.flatMap { ChartChange(price: price, first: $0, day: dayChange(price), oneDay: showsDay) }
  }

  /// The day's change of the shown symbol at `price` from the previous close (`DayChange`), as
  /// Webull shows it; nil unless today's session is shown live and a screener listed the symbol
  /// today (the bars carry no previous close).
  private func dayChange(_ price: Double) -> Decimal? {
    guard isLive, showsDay, let symbol else { return nil }
    return DayChange.fraction(price: Money.decimal(price), previousClose: DayChange.previousClose(symbol, flow: model.flow))
  }

  /// Redrawn only when its symbols change: a status refresh rebuilt the open menu on iPadOS, which
  /// sent its list back to the top under the finger (Duo, 2026-11-26: a tap meant for ZNTH picked
  /// PRQX).
  private var symbolMenu: some View {
    SymbolMenu(symbol: symbol, symbols: symbols, pick: { pick($0) }).equatable()
  }

  // MARK: Controls

  /// The period row (the minutes chip, then Daily, Weekly, Monthly, Quarterly), the chart type
  /// and the chart tools, with zoom, the rail and the live pill on the right; in a narrow window
  /// the chart type and everything after it wrap onto a second row.
  private var controls: some View {
    ZStack {
      // Kept under a tool's controls: the row keeps its height, the zoom its keys, and the
      // tools' popover that opened the tool closes from where it stands.
      let tool = replayed || chart.drawings.isOpen
      chartControls
        .opacity(tool ? 0 : 1)
        .allowsHitTesting(!tool)
        .accessibilityHidden(tool)
      if replayed {
        replayBar
      } else if chart.drawings.isOpen {
        @Bindable var drawings = chart.drawings
        DrawingBar(board: $drawings.board, wide: true) { drawings.close() }
      }
    }
  }

  private var chartControls: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.xs) {
        periodChips.fixedSize()
        separator
        kindButton.fixedSize()
        toolsButton.fixedSize()
        Spacer(minLength: Tokens.Space.s)
        tools
      }
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        periodChips.fixedSize()
        HStack(spacing: Tokens.Space.xs) {
          kindButton.fixedSize()
          toolsButton.fixedSize()
          Spacer(minLength: Tokens.Space.s)
          tools
        }
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  /// Zoom, the decisions toggle and the live pill, at the right end of the controls.
  private var tools: some View {
    HStack(spacing: Tokens.Space.xs) {
      zoomButtons
      // The whole screen has its own side column and live mark.
      if !full { decisionsToggle }
      if !full && barsAreLive { livePill }
    }
    .fixedSize()
  }

  private var separator: some View {
    Rectangle()
      .fill(Palette.separatorStrong)
      .frame(width: Tokens.Stroke.thin, height: Self.separatorHeight)
      .padding(.horizontal, Tokens.Space.xs)
  }

  /// The period the row shows and changes: the active chart's.
  private var rowPeriod: ChartPeriod? { secondActive ? second.period : period }
  private var rowMinutes: Timeframe { secondActive ? second.minutes : shownMinutes }

  private func pick(_ period: ChartPeriod) {
    if secondActive { second.choose(period) } else { choose(period) }
  }

  /// The active chart's window and candles, for the zoom and the scroller.
  private var window: Binding<Viewport> { secondActive ? $second.viewport : $viewport }
  private var windowPlot: ChartPlot? { secondActive ? secondPlot : plot }

  /// The shown period; nil for a range and interval no period reads (kept from before the period
  /// row until the screen appears).
  private var period: ChartPeriod? { ChartPeriod(range: range, timeframe: interval) }

  /// The minutes chip's candle length: the last one chosen while the period row offers it.
  private var shownMinutes: Timeframe {
    ChartPeriod.minuteChoices.contains(minutes) ? minutes : ChartRange.oneDay.openingInterval
  }

  /// Shows `period`: its range in its candle length.
  private func choose(_ period: ChartPeriod) {
    if case .minutes(let timeframe) = period { minutes = timeframe }
    range = period.range
    timeframe = period.timeframe
  }

  /// The minutes chip ("1m ▾", which opens the candle lengths of one day in a popover), then the
  /// longer periods.
  private var periodChips: some View {
    HStack(spacing: Tokens.Space.xs) {
      Button { showsMinutes = true } label: {
        HStack(spacing: Tokens.Space.xxs) {
          Text(Self.title(rowMinutes))
          Image(systemName: Self.menuSymbol)
            .imageScale(.small)
        }
      }
      .buttonStyle(.chip(selected: rowPeriod?.isMinutes ?? false))
      .tip(Text(L10n.Chart.minutesPerCandle))
      .accessibilityLabel(Text(L10n.Chart.minutesPerCandle))
      .accessibilityValue(Text(Self.title(rowMinutes)))
      .choicePanel(isPresented: $showsMinutes) { popover in
        ChoicePanel(title: L10n.Chart.minutesPerCandle, popover: popover) { showsMinutes = false } content: {
          ChipFlow(spacing: Tokens.Space.s) {
            ForEach(ChartPeriod.minuteChoices) { item in
              Button {
                showsMinutes = false
                pick(.minutes(item))
              } label: {
                Text(Self.title(item))
              }
              .buttonStyle(.chip(selected: rowPeriod == .minutes(item)))
            }
          }
        }
      }
      ForEach(ChartPeriod.longer, id: \.self) { item in
        Button { pick(item) } label: { Text(Self.title(item)) }
          .buttonStyle(.chip(selected: rowPeriod == item))
      }
    }
  }

  /// "Daily", "Weekly", "Monthly", "Quarterly"; the minutes as their interval ("5m").
  static func title(_ period: ChartPeriod) -> LocalizedStringResource {
    switch period {
    case .minutes(let timeframe): title(timeframe)
    case .day: L10n.Chart.periodDaily
    case .week: L10n.Chart.periodWeekly
    case .month: L10n.Chart.periodMonthly
    case .quarter: L10n.Chart.periodQuarterly
    }
  }

  /// "1m", "5m", "1h": the interval as charting apps name it.
  static func title(_ timeframe: Timeframe) -> LocalizedStringResource {
    switch timeframe {
    case .d1: L10n.Chart.intervalDay
    case .w1: L10n.Chart.intervalWeek
    case .mo1: L10n.Chart.intervalMonth
    case .q1: L10n.Chart.intervalQuarter
    default: timeframe.hours.map(L10n.Chart.intervalHours) ?? L10n.Chart.intervalMinutes(timeframe.minutes ?? 1)
    }
  }

  /// The chart type: a chip with the chosen type's drawing (its name in the tooltip and for
  /// VoiceOver) that opens the design's chart-type choice in a popover (`ChartKindSheet`), never a
  /// menu. Only the drawing, so the row keeps its width whatever the type's name.
  private var kindButton: some View {
    let kind = secondActive ? $second.kind : $kind, shown = kind.wrappedValue
    return Button {
      showsKinds = true
    } label: {
      DesignGlyphView(shown.glyph, side: Self.kindGlyphSide)
    }
    .buttonStyle(.chip(selected: showsKinds))
    .tip(Text(shown.title))
    .accessibilityLabel(Text(ChartKindWords.title))
    .accessibilityValue(Text(shown.title))
    .chartKindSheet(isPresented: $showsKinds, selection: kind)
  }

  /// Side of the chart type's drawing on its chip, in points.
  static let kindGlyphSide: CGFloat = 14

  /// The chart tools' button, selected while their popover is open.
  private var toolsButton: some View {
    chip(Self.toolsSymbol, title: L10n.Chart.tools, selected: showsTools) { showsTools = true }
      .tip(Text(L10n.Chart.tools))
      .choicePanel(isPresented: $showsTools) { popover in
        ChartToolsPanel(popover: popover, showsDay: showsDay, drawings: chart.drawings, comparison: chart.comparison,
          symbols: symbols, symbol: symbol, draw: openDrawing, two: turnTwo, hasTwo: second.isOpen, replay: openReplay,
          backToLive: backToLive) { showsTools = false }
      }
  }

  /// Back to the whole live day with the newest candle, the view the chart opens on; nil off the
  /// live day, without candles, or while the chart already shows that view.
  private var backToLive: (@MainActor () -> Void)? {
    guard isLive, rowPeriod?.range == .oneDay, candleCount > 0, window.wrappedValue != Viewport.opening else { return nil }
    return {
      showsTools = false
      withAnimation(Tokens.Motion.quick) { window.wrappedValue.fit() }
    }
  }

  /// A chip showing one symbol, named for VoiceOver.
  private func chip(
    _ systemImage: String, title: LocalizedStringResource, selected: Bool = false, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) { Image(systemName: systemImage) }
      .buttonStyle(.chip(selected: selected))
      .accessibilityLabel(Text(title))
  }

  private var zoomButtons: some View {
    let window = self.window, viewport = window.wrappedValue
    return HStack(spacing: Tokens.Space.xs) {
      chip(Self.zoomOutSymbol, title: L10n.Chart.zoomOut) { window.wrappedValue.zoomOut(total: candleCount) }
        .keyboardShortcut(Viewport.zoomOutKey, modifiers: .command)
        .tip(Text(L10n.Chart.zoomOutHelp))
        .disabled(viewport.shown(total: candleCount) == nil)
      chip(Self.zoomInSymbol, title: L10n.Chart.zoomIn) { window.wrappedValue.zoomIn(total: candleCount) }
        .keyboardShortcut(Viewport.zoomInKey, modifiers: .command)
        .tip(Text(L10n.Chart.zoomInHelp))
        .disabled(!viewport.canZoomIn(total: candleCount))
      chip(Self.fitSymbol, title: L10n.Chart.fit) { window.wrappedValue.fit() }
        .keyboardShortcut(Viewport.fitKey, modifiers: .command)
        .tip(Text(L10n.Chart.fitHelp))
        .disabled(!viewport.canFit(total: candleCount))
    }
    .disabled(candleCount == 0)
  }

  /// "scroll history": a slider over the candles that moves the zoomed window; at the newest
  /// candles (and disabled) while the whole range is shown.
  private var historyScroller: some View {
    let total = candleCount, plot = windowPlot, window = self.window, viewport = window.wrappedValue
    let shown = viewport.shown(total: total) ?? Double(total)
    let last = max(Double(total) - shown, 0).rounded(.down)
    return HStack(spacing: Tokens.Space.m) {
      Text(L10n.Chart.scrollHistory)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
        .fixedSize()
      Slider(
        value: Binding(
          get: {
            guard let plot, let position = viewport.position, let index = plot.index(at: position) else { return last }
            return min(Double(index), last)
          },
          set: { value in
            guard let plot, plot.candles.indices.contains(Int(value)) else { return }
            window.wrappedValue.position = Int(value) >= Int(last) ? nil : plot.candles[Int(value)].start
          }),
        in: 0...max(last, 1))
      .tint(Palette.highlight)
      .controlSize(.small)
      .disabled(viewport.shown(total: total) == nil)
    }
    .tip(Text(L10n.Chart.scrollHistoryHelp))
  }

  /// "● LIVE" while the chart follows the live day; its dot pulses once per new M1 bar.
  private var livePill: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.chip, style: .continuous)
    return HStack(spacing: Tokens.Space.xs) {
      PulseDot(Palette.profit, size: Tokens.Size.dotSmall, event: chart.newestBar)
      Text(L10n.Chart.live).textCase(.uppercase)
    }
    .font(Tokens.Typography.label)
    .foregroundStyle(Palette.profitText)
    .padding(.horizontal, Tokens.Space.s)
    .padding(.vertical, Tokens.Space.xs + Tokens.Space.xxs)
    .background(Palette.profit.opacity(Tokens.Opacity.wash), in: shape)
    .overlay(shape.strokeBorder(Palette.profit, lineWidth: Tokens.Stroke.thin))
    .tip(Text(L10n.Chart.liveHelp))
    .transition(.opacity)
  }

  private var decisionsToggle: some View {
    Toggle(isOn: $showDecisions) {
      Image(systemName: Self.railSymbol)
    }
    .toggleStyle(.chip)
    .keyboardShortcut(Self.decisionsKey, modifiers: [.command, .option])
    .tip(Text(L10n.Chart.decisionsHelp))
    .accessibilityLabel(Text(L10n.Chart.decisions))
    .accessibilityIdentifier(Self.decisionsToggleID)
  }

  // MARK: Content

  /// What is drawn: the replay's minute, else the shown day or range.
  private var plot: ChartPlot? { replayed ? chart.replayPlot(timeframe: interval) : dayPlot }

  /// The shown bars or range as candles and lines, under a replay too; built once per new read,
  /// range or interval (ChartModel).
  /// On a recorded day a range beyond one day ends on that day, not today. Nil while the candles
  /// read last are another symbol's.
  private var dayPlot: ChartPlot? {
    guard let daySymbol, chart.holds(daySymbol) else { return nil }
    return chart.plot(timeframe: dayInterval, range: range, today: todaySession, through: model.isLive ? nil : model.shownDay)
  }

  /// Today's session from the calendar (GET /jobs) while the shown day is today: the Day chart
  /// keeps the rest of the day to the extended close (mockup v113).
  private var todaySession: SessionSpan? {
    guard model.isLive, let session = model.jobs?.session, session.day == model.shownDay else { return nil }
    return SessionSpan(session)
  }

  /// Candles the zoom counts with.
  private var candleCount: Int { windowPlot?.slots ?? 0 }

  /// What the second chart's candles are read of: the shown day's, of its own symbol while the day
  /// lists it.
  private var secondReading: ChartReading {
    let own = second.symbol.flatMap { symbols.contains($0) ? $0 : nil }
    return ChartReading(endpoint: model.endpoint, symbol: own ?? symbol, day: model.shownDay, live: model.isLive,
      range: second.period.range, interval: second.period.timeframe)
  }
  private var secondPlot: ChartPlot? { second.plot(secondReading, today: todaySession) }

  /// The chart, and while two are open the second one beside it. The first keeps its place, so it
  /// is not built again.
  private var charts: some View {
    HStack(alignment: .top, spacing: .zero) {
      VStack(spacing: .zero) {
        if second.isOpen {
          ChartHalfHeader(symbol: symbol, period: period.map { Self.title($0) }, active: !second.isActive,
            second: Optional<ChartHalfHeader<FullChartSymbolList>.Second>.none) { second.isActive = false }
          HalfReadout(plot: plot, pointer: pointer, loading: loadingBars)
        }
        // The card's rounded corner cuts nothing of a half: its panes stand off the edges.
        content.padding(.horizontal, second.isOpen ? Tokens.Space.s : .zero)
      }
      .frame(maxWidth: .infinity, alignment: .top)
      .simultaneousGesture(TapGesture().onEnded { second.isActive = false }, isEnabled: second.isOpen)
      if second.isOpen {
        VStack(spacing: .zero) {
          ChartHalfHeader(symbol: secondReading.symbol, period: Self.title(second.period), active: second.isActive,
            second: secondHeader) { second.isActive = true }
          SecondChartView(second: second, reading: secondReading, today: todaySession,
            lines: lines(second.kind), marks: showMarks, orderLines: showOrderLines)
        }
        .frame(maxWidth: .infinity, alignment: .top)
        // Over the half, so it is as tall as the charts and does not stretch their card.
        .overlay(alignment: .leading) { FullChartRule(vertical: true) }
        .simultaneousGesture(TapGesture().onEnded { second.isActive = true })
        .background { PointerLink(link: second.link, first: pointer, second: second.pointer, plot: plot, other: secondPlot) }
      }
    }
  }

  private var secondHeader: ChartHalfHeader<FullChartSymbolList>.Second {
    ChartHalfHeader.Second(choosing: $choosesSecond, close: { second.close() }, symbols: { popover in
      FullChartSymbolList(symbols: symbols, selected: secondReading.symbol, open: Set(model.positionSymbols),
        popover: popover, pick: { second.symbol = $0 }, close: { choosesSecond = false })
    })
  }

  /// The lines and panes chosen, for a chart drawn as `kind`. The averages and bands of the price
  /// give way to compared symbols' lines, and the studies' panes to a second chart.
  private func lines(_ kind: ChartKind, compared: Bool = false) -> ChartLines {
    let studies = !second.isOpen
    return ChartLines(
      kind: kind, vwap: showVWAP && !compared, fastEMA: showFastEMA && !compared, slowEMA: showSlowEMA && !compared,
      movingAverages: showMovingAverages && !compared, bollinger: showBollinger && !compared, volume: showVolume,
      macd: showMACD && studies, rsi: showRSI && studies, stochastic: showStochastic && studies,
      obv: showOBV && studies, atr: showATR && studies, extremes: showExtremes)
  }

  /// Whether the trades and decisions are drawn: one day only, while Trades is on.
  private var marked: Bool { showsDay && showMarks }
  /// Whether the position's lines are drawn: one day only, while Order lines is on.
  private var ordersDrawn: Bool { showsDay && showOrderLines }

  @ViewBuilder private var content: some View {
    if let symbol, let plot {
      let comparison = chart.comparison.comparison(symbol, over: plot.real, interval)
      CandleChart(
        plot: plot,
        lines: lines(kind, compared: comparison != nil),
        marks: marked ? ChartMarkers.marks(trades: trades, place: plot.drawnTime) : [],
        // The position's lines start at its entry minute: on one day only, as its trades.
        levels: ordersDrawn ? ChartMarkers.levels(holding: holding, place: plot.drawnTime) : [],
        // The strategy's reasons are the whole day's: in a replay they would tell what comes.
        decisions: marked && !replayed
          ? ChartMarkers.decisionMarks(decisions: chart.decisions?.decisions ?? [], real: plot.real,
            fills: EntryFill.all(trades: trades,
              position: model.isLive ? model.positions.first { $0.id == symbol }?.position : nil),
            place: plot.drawnTime) : [],
        // Only the shown live day and intraday ranges reaching today still change.
        live: isLive && (showsDay || interval.isIntraday),
        livePrice: livePrice,
        currentPrice: { [model, symbol, replayed] in replayed ? nil : Self.livePrice(of: symbol, in: model) },
        closesAt: chart.formingClosesAt(plot), botClockOffset: model.botClockOffset,
        viewport: $viewport, pointer: pointer, drawings: chart.drawings, comparison: comparison, closePane: { close($0) })
        // The bot's status arrives every few seconds and redraws this screen; the chart itself
        // only when what it draws changed.
        .equatable()
        .id(ChartID(symbol: symbol, day: chart.replay.day ?? model.shownDay, timeframe: interval,
          range: replayed ? .oneDay : range, replayed: replayed))
        .tourTarget(.chart)
    } else if replayed {
      notReplayed
    } else if symbol == nil, let cause = model.dayUnreadCause {
      // The day's document could not be read: why, never "nothing to chart".
      inSlot {
        UnavailableState(L10n.Trades.dayUnavailable(DayText.day(model.shownDay)),
          message: L10n.Trades.dayUnavailableDetail, cause: cause)
      }
    } else if symbol == nil && (model.connectionState.isNeverConnected || model.dayUnread) {
      // Nothing was read yet: not "nothing to chart", which says the day is empty.
      inSlot { OfflineOutline(Tokens.Loading.manyLines).frame(maxHeight: .infinity, alignment: .top) }
    } else if symbol == nil {
      inSlot { empty(L10n.Chart.noSymbols, detail: L10n.Chart.noSymbolsDetail, symbol: "chart.xyaxis.line") }
    } else if let error = chart.error {
      // Why, in the person's language; while the link is down the card waits calmly.
      inSlot {
        UnavailableState(L10n.Chart.barsUnavailable,
          message: showsDay ? L10n.Chart.barsUnavailableDetail : L10n.Chart.candlesUnavailableDetail, cause: error)
      }
    } else if let symbol, loadingBars {
      // After a short grace, so a quick answer swaps in with no loader frame.
      AfterGrace {
        LoadingChart(
          caption: L10n.Chart.loadingBars(symbol, interval: String(localized: Self.title(interval))),
          studies: studyCount)
      }
    } else if !showsDay, let cause = chart.rangeCause {
      inSlot { empty(L10n.Chart.noBars, detail: L10n.Chart.noCandlesDetail(cause), symbol: "chart.bar.xaxis") }
    } else {
      inSlot { empty(L10n.Chart.noBars, detail: L10n.Chart.noBarsDetail, symbol: "chart.bar.xaxis") }
    }
  }

  /// What stands in the chart's place while a day to replay is read, and why it is not played.
  @ViewBuilder private var notReplayed: some View {
    switch chart.replay.phase {
    case .failed(let cause):
      inSlot { UnavailableState(ReplayWords.failed, message: ReplayWords.tryAnother, cause: cause) }
    case .empty:
      inSlot { empty(L10n.Chart.noBars, detail: ReplayWords.noBars, symbol: "chart.bar.xaxis") }
    case .closed, .loading, .open:
      AfterGrace {
        LoadingChart(
          caption: symbol.map { L10n.Chart.loadingBars($0, interval: String(localized: Self.title(interval))) }
            ?? L10n.Common.loading,
          studies: studyCount)
      }
    }
  }

  /// Study panes enabled (volume, MACD, RSI, stochastic, OBV, ATR).
  private var studyCount: Int {
    let lines = lines(kind)
    return [lines.volume, lines.macd, lines.rsi, lines.stochastic, lines.obv, lines.atr].filter { $0 }.count
  }

  /// Turns off a study pane from its × (the same setting as its chip).
  private func close(_ pane: ChartPane) {
    switch pane {
    case .volume: showVolume = false
    case .macd: showMACD = false
    case .rsi: showRSI = false
    case .stochastic: showStochastic = false
    case .obv: showOBV = false
    case .atr: showATR = false
    case .price: break
    }
  }

  /// `state` centred in the chart's place at the loading chart's size, which is the chart's.
  private func inSlot<Shown: View>(@ViewBuilder _ state: @escaping () -> Shown) -> some View {
    ChartStateSlot(studies: studyCount, state: state)
  }

  private func empty(_ title: LocalizedStringResource, detail: LocalizedStringResource, symbol: String) -> some View {
    ChartEmpty(title: title, detail: detail, symbol: symbol)
  }
}

/// A state centred in the chart's place at the loading chart's size, which is the chart's.
struct ChartStateSlot<Shown: View>: View {
  /// Study panes enabled (volume, MACD, RSI, stochastic, OBV, ATR).
  let studies: Int
  @ViewBuilder let state: () -> Shown

  var body: some View {
    LoadingChart(caption: L10n.Common.loading, studies: studies)
      .hidden()
      .accessibilityHidden(true)
      .overlay { state() }
  }
}

/// Why there is no candle to draw.
struct ChartEmpty: View {
  let title: LocalizedStringResource
  let detail: LocalizedStringResource
  let symbol: String

  var body: some View {
    ContentUnavailableView {
      Label { Text(title) } icon: { Image(systemName: symbol) }
    } description: {
      Text(detail)
    }
  }
}

/// The readout's figures (time, open, high, low, close, volume) in its font, while the bars load.
struct ReadoutSkeleton: View {
  var body: some View {
    HStack(spacing: Tokens.Space.m) {
      ForEach(0..<SkeletonSample.readoutFigures, id: \.self) { _ in
        Text(verbatim: Money.price(SkeletonSample.price))
          .skeleton(true)
      }
    }
    .font(Tokens.Typography.annotation)
    .fixedSize()
  }
}

/// The chart while its bars load (mockup v102, loader E): the price pane's grid, a faint candle
/// silhouette that builds in left to right, its price axis, every enabled study pane, and the
/// time axis, as skeleton in the very panes the chart will take (`PaneStack`); "Loading ABCD · 1 min bars" in its top left. The toolbar
/// above stays live.
struct LoadingChart: View {
  let caption: LocalizedStringResource
  /// Study panes enabled (volume, MACD, RSI, stochastic, OBV, ATR).
  let studies: Int
  @Environment(\.fullChart) private var fullChart

  /// The silhouette's candles and the price pane's grid lines across and down, as the board's.
  static let candles = 60
  static let rows = 6
  static let columns = 7
  /// Width of the price axis beside the plot, as the chart's.
  static let axis = CandleChart.axisLabelWidth + Tokens.Space.s

  var body: some View {
    Skeleton(nil) {
      PaneStack(fills: fullChart?.wrappedValue == true) {
        SkeletonCandles(candles: Self.candles, rows: Self.rows, columns: Self.columns, axisWidth: Self.axis,
          showsTime: studies == 0, builds: true)
        ForEach(0..<studies, id: \.self) { index in
          VStack(spacing: 0) {
            SkeletonGridLine()
            SkeletonPane(axisWidth: Self.axis)
            if index == studies - 1 {
              SkeletonTimeAxis(columns: Self.columns, axisWidth: Self.axis)
                .frame(height: Tokens.Chart.timeAxisHeight)
            }
          }
        }
      }
    }
    .overlay(alignment: .topLeading) {
      Text(caption)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(Tokens.Space.s)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(caption))
    .accessibilityAddTraits(.updatesFrequently)
  }
}

/// Identity of a drawn chart: a new symbol, day, timeframe or range redraws it from the start.
struct ChartID: Hashable {
  let symbol: String
  let day: WireDate
  let timeframe: Timeframe
  let range: ChartRange
  let replayed: Bool
}

/// Which lines and panes the chart draws, and how it draws the price.
struct ChartLines: Equatable {
  let kind: ChartKind
  let vwap: Bool
  let fastEMA: Bool
  let slowEMA: Bool
  let movingAverages: Bool
  let bollinger: Bool
  /// The volume pane under the price pane.
  let volume: Bool
  let macd: Bool
  let rsi: Bool
  let stochastic: Bool
  /// The on-balance volume pane.
  let obv: Bool
  let atr: Bool
  /// The highest and lowest price on screen, marked on the price axis.
  let extremes: Bool
}

/// The visible window of the chart: how many candles fit, and where it is scrolled.
struct Viewport: Equatable {
  /// Candles on screen, fractional while a pinch follows the fingers; nil shows the whole day.
  var visible: Double?
  /// Opening time of the first candle on screen; nil follows the newest candle.
  var position: Date?

  /// The closest zoom still shows this many candles.
  static let minimumVisible = 12
  /// The window a chart opens on: the whole range (mockup v113: Day opens on its whole extended
  /// session in 5-minute candles, 5D on its five days in 30-minute ones); zoom in to read closer.
  static let opening = Viewport()
  /// Candles a replay opens on, following its newest one: about the iPhone's room for each
  /// (`ChartViewport.defaultVisible`) on a chart this wide.
  static let replayVisible = 90.0
  static let replay = Viewport(visible: replayVisible)

  /// Candles on screen out of `total`; nil when the window holds them all (a range shorter than
  /// the window shows whole).
  func shown(total: Int) -> Double? {
    guard let visible, visible < Double(total) else { return nil }
    return visible
  }
  /// Key equivalents of the zoom buttons (with ⌘), as in Apple's apps.
  static let zoomInKey: KeyEquivalent = "="
  static let zoomOutKey: KeyEquivalent = "-"
  static let fitKey: KeyEquivalent = "0"

  /// Zoom in would show fewer candles: more than `minimumVisible` are on screen.
  func canZoomIn(total: Int) -> Bool { (shown(total: total) ?? Double(total)) > Double(Self.minimumVisible) }

  /// Fit would change the window: it is zoomed in or scrolled back from the newest candle.
  func canFit(total: Int) -> Bool { shown(total: total) != nil || position != nil }

  /// Shows fewer candles, down to `minimumVisible`.
  mutating func zoomIn(total: Int) {
    let next = max(Self.minimumVisible, Int(((shown(total: total) ?? Double(total)) / Tokens.Chart.zoomStep).rounded()))
    visible = next >= total ? nil : Double(next)
  }

  /// Shows more candles, up to the whole day.
  mutating func zoomOut(total: Int) {
    guard let visible = shown(total: total) else {
      visible = nil
      return
    }
    let next = Int((visible * Tokens.Chart.zoomStep).rounded())
    self.visible = next >= total ? nil : Double(next)
  }

  /// Shows `count` candles (a pinch, so a fraction of a candle too: the window follows the fingers
  /// smoothly), within `minimumVisible` and the whole day.
  mutating func show(_ count: Double, total: Int) {
    let next = max(Double(Self.minimumVisible), count)
    visible = next >= Double(total) ? nil : next
  }

  /// Moves a scrolled window by `shift` seconds, with its candles; one that follows the newest
  /// candle keeps following it.
  mutating func move(by shift: TimeInterval) { position = position?.addingTimeInterval(shift) }

  /// Before a new candle comes: a window `length` seconds long that shows the `end` of the newest
  /// one follows the next; one scrolled back from it stays where it is.
  mutating func follow(end: Date, length: TimeInterval) {
    if let position, position.addingTimeInterval(length) >= end { self.position = nil }
  }

  /// Shows the whole day.
  mutating func fit() {
    visible = nil
    position = nil
  }
}

#if DEBUG
#Preview {
  ChartView()
    .environment(PreviewAPI.model())
    .environment(ChartModel())
    .frame(width: PreviewAPI.windowWidth, height: PreviewAPI.windowHeight)
}
#endif
