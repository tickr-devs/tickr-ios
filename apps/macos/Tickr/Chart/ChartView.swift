import SwiftUI
import TickrDesign
import TickrKit

/// Chart screen: the symbol with its last price and the pointed candle's values on top, the range,
/// interval, chart type, zoom and study chips under it, then the candles of the shown day (or a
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
  @AppStorage(Keys.timeframe) private var timeframe: Timeframe = ChartRange.oneDay.openingInterval
  @AppStorage(Keys.range) private var range: ChartRange = .oneDay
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
  @AppStorage(Keys.decisions) private var showDecisions = true

  /// Settings keys of the chart's choices; Trades sets `symbol` for "Show on Chart".
  enum Keys {
    /// The symbol the chart shows.
    static let symbol = "chart.symbol"
    /// The candle timeframe.
    static let timeframe = "chart.timeframe"
    /// How far back the chart reaches.
    static let range = "chart.range"
    /// Whether the VWAP line is drawn.
    static let vwap = "chart.vwap"
    /// Whether the fast EMA line is drawn.
    static let fastEMA = "chart.emaFast"
    /// Whether the slow EMA line is drawn.
    static let slowEMA = "chart.emaSlow"
    /// Whether the volume pane is shown.
    static let volume = "chart.volume"
    /// Whether the ATR pane is shown.
    static let atr = "chart.atr"
    /// The chart type (`ChartKind`), stored by its raw value.
    static let style = "chart.style"
    /// Whether the moving-average lines are drawn.
    static let movingAverages = "chart.movingAverages"
    /// Whether the Bollinger bands are drawn.
    static let bollinger = "chart.bollinger"
    /// Whether the MACD pane is shown.
    static let macd = "chart.macd"
    /// Whether the RSI pane is shown.
    static let rsi = "chart.rsi"
    /// Whether the stochastic pane is shown.
    static let stochastic = "chart.stochastic"
    /// Whether the on-balance volume pane is shown.
    static let obv = "chart.obv"
    /// Whether the trades, the position's levels and the decisions are drawn on the price pane.
    static let marks = "chart.marks"
    /// Whether the rail (symbols, the explain card, the position) is shown beside the chart.
    static let decisions = "chart.decisions"
  }

  /// Height of the separators between chip groups, in points.
  static let separatorHeight: CGFloat = 20

  /// Settings keys of the study panes under the price pane (`CandleChart`'s `PaneStack`).
  static let paneKeys = [Keys.volume, Keys.atr, Keys.rsi, Keys.macd, Keys.stochastic, Keys.obv]
  /// Rows of controls the window's least height holds: the range, interval and style chips
  /// wrapped onto two rows (the controls' narrow form) and the study chips on two. At the
  /// window's least width (841 points, the rail open) the study chips took two rows (read from
  /// the window on main and with the OBV chip, 2026-12-20); at 1280 points the OBV chip moved
  /// TRADES onto a second row too.
  static let leastControlRows = 4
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

  /// What a read depends on: a change starts a new read and forgets the old bars.
  private struct LoadKey: Equatable {
    let endpoint: APIClient.Endpoint
    let symbol: String?
    let day: WireDate
    let live: Bool
    let range: ChartRange
    let interval: Timeframe
    /// Counts the link's returns that found a failed read: each one loads the chart again.
    let recoveries: Int
  }

  var body: some View {
    // The rail as a fixed-width pane beside the chart, not an `.inspector` split: on macOS 27
    // every split-view form (nested in the screen, or a column of the window) let the columns'
    // least sizes and safe areas resize each other inside AppKit's layout pass until it threw
    // ("needs another Update Constraints in Window pass").
    HStack(alignment: .top, spacing: Tokens.Space.l) {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        header
        controls
        content
          .padding(Tokens.Space.s)
          // A chart, its skeleton and a note in its place are all exactly as tall as its panes
          // (`PaneStack`), so nothing under the card moves between them.
          .frame(maxWidth: .infinity, alignment: .top)
          .background(Palette.surfaceSunken, in: .rect(cornerRadius: Tokens.Radius.card))
          // Nothing the chart draws (crosshair, tags) reaches past its card.
          .clipShape(.rect(cornerRadius: Tokens.Radius.card))
          .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.card)
              .strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin))
        historyScroller
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
      if showDecisions {
        ChartRail(
          symbol: symbol, symbols: symbols, pick: { picked = $0 }, plot: showsDay ? plot : nil, pointer: pointer,
          decisions: chart.decisions, error: chart.decisionsError, showsDay: showsDay,
          position: model.positions.first { $0.id == symbol })
          .frame(width: ChartRail.width)
          .frame(maxHeight: .infinity, alignment: .top)
          .transition(.moving(from: .trailing, reduceMotion: reduceMotion))
      }
    }
    .padding(Tokens.Space.l)
    .animation(Tokens.Motion.standard, value: showDecisions)
    // Mockup v113: a range opens on its own interval (Day 5m, 5D 30m).
    .onChange(of: range) { _, new in timeframe = new.openingInterval }
    // Back from a cut: a chart whose read failed while the link was down is read again at once
    // (a recorded day or a daily range has no next reload of its own).
    .onChange(of: model.connectionState.failure == nil) { _, up in
      if up, chart.error != nil { recoveries += 1 }
    }
    .task(id: LoadKey(
      endpoint: model.endpoint, symbol: symbol, day: model.shownDay, live: model.isLive, range: range,
      interval: interval, recoveries: recoveries)
    ) {
      await keepLoading()
    }
    // The bot's newest minutes over the live day's market data (every range reaches today).
    .task(id: LiveMinutesKey(endpoint: model.endpoint, symbol: symbol, live: model.isLive)) {
      guard model.isLive, let symbol else {
        chart.forgetLiveMinutes()
        return
      }
      await chart.followLiveMinutes(endpoint: model.endpoint, symbol: symbol)
    }
    // Scrolled back to within a screen of the first candle while zoomed in: the page before it is
    // read and put in front, beyond one day.
    .onChange(of: viewport.position) { readOlderNearStart() }
  }

  /// Reads the page before the first candle when the zoomed window is within one screen of it,
  /// then moves the window with the candles it showed (their drawn times move when older ones
  /// come in front).
  private func readOlderNearStart() {
    guard !showsDay, chart.hasOlder, let symbol, let plot, let position = viewport.position,
      let shown = viewport.shown(total: plot.candles.count), let first = plot.candles.first,
      position <= first.start.addingTimeInterval(shown * plot.timeframe.seconds)
    else { return }
    let before = plot.candles
    let asked = (endpoint: model.endpoint, interval: interval, range: range)
    Task {
      await chart.loadOlder(endpoint: asked.endpoint, symbol: symbol, interval: asked.interval, range: asked.range)
      guard let after = self.plot?.candles, let shift = ChartPaging.shift(after, after: before),
        let held = viewport.position
      else { return }
      viewport.position = held.addingTimeInterval(shift)
    }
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
    let document = model.isLive ? model.todayDocument : model.dayDocument
    let all = model.positionSymbols + (document?.barSymbols ?? []) + model.shownTrades.map(\.symbol)
      + ChartRail.watched(model.watching) + ChartRail.candidates(model.flow).map(\.symbol)
    var seen = Set<String>()
    return all.filter { seen.insert($0).inserted }
  }

  /// The picked symbol while it has something to show, else the first that does. Read many times
  /// per update: it scans the sources once each instead of building `symbols` (well over a
  /// thousand on a live day) on every read.
  private var symbol: String? {
    let document = model.isLive ? model.todayDocument : model.dayDocument
    // In `symbols`' order, each source read only when the ones before did not answer.
    let sources: [() -> [String]] = [{ model.positionSymbols }, { document?.barSymbols ?? [] },
      { model.shownTrades.map(\.symbol) }, { ChartRail.watched(model.watching) },
      { ChartRail.candidates(model.flow).map(\.symbol) }]
    if !picked.isEmpty, sources.contains(where: { $0().contains(picked) }) { return picked }
    return sources.lazy.compactMap { $0().first }.first
  }

  /// The picked interval while the range offers it, else the one the range opens on.
  private var interval: Timeframe { range.interval(keeping: timeframe) }

  /// Whether the chart shows the shown day (with its trades and decisions), not a longer range.
  private var showsDay: Bool { range == .oneDay }

  /// The shown symbol's live bid (GET /quotes) while the chart shows the live day; nil otherwise or
  /// without a live quote, and then the last closed candle stands for the price.
  private var livePrice: Double? {
    guard model.isLive, showsDay, let symbol, let live = model.livePrice(symbol) else { return nil }
    return NSDecimalNumber(decimal: live.bid).doubleValue
  }

  private func keepLoading() async {
    chart.clear()
    chart.hasSymbol = symbol != nil
    viewport = Viewport.opening
    pointer.unpin()
    pointer.index = nil
    guard let symbol else { return }
    let endpoint = model.endpoint
    let day = model.shownDay
    let live = model.isLive
    guard showsDay else {
      let shownRange = range
      let shownInterval = interval
      // Market data over several sessions or months: it reaches today whatever day is shown, and
      // only intraday candles (five sessions) still change during the day.
      repeat {
        await chart.loadRange(endpoint: endpoint, symbol: symbol, interval: shownInterval, range: shownRange)
        guard shownInterval.isIntraday else { return }
        try? await Task.sleep(for: .seconds(Pace.chartSeconds))
      } while !Task.isCancelled
      return
    }
    let shownInterval = interval
    repeat {
      // Today's session from market data, every session of it; a recorded day from the capture.
      if live {
        await chart.loadToday(endpoint: endpoint, symbol: symbol, interval: shownInterval, day: day)
      } else {
        await chart.load(endpoint: endpoint, symbol: symbol, day: day)
      }
      await chart.loadDecisions(endpoint: endpoint, symbol: symbol, day: day)
      guard live else { return }
      // Market data is read at the chart's own pace (the bot keeps it a while); the capture's at
      // the bars' pace.
      try? await Task.sleep(for: .seconds(chart.dayChart != nil ? Pace.chartSeconds : Pace.barsSeconds))
    } while !Task.isCancelled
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
      Text(verbatim: Percent.signed(fraction: SkeletonSample.change))
        .font(Tokens.Typography.calloutMono)
        .skeleton(true)
    }
    if !loadingBars, let last = plot?.candles.last {
      // The live bid where the bot's quotes have one, else the last closed candle's close.
      let price = livePrice ?? last.close
      Text(verbatim: Money.price(price))
        .font(Tokens.Typography.quote)
        // Coloured as the day's change beside it when there is one, so the two never disagree;
        // else by the last candle.
        .foregroundStyle(Palette.result(dayChange(price) ?? Money.decimal(price - last.open)))
        .contentTransition(.numericText(value: price))
        .animation(Tokens.Motion.quick, value: price)
    }
    if !loadingBars, let last = plot?.candles.last, let change = dayChange(livePrice ?? last.close) {
      Text(verbatim: Percent.signed(fraction: change))
        .font(Tokens.Typography.calloutMono)
        .foregroundStyle(Palette.result(change))
        .tip(Text(L10n.Chart.dayChangeHelp))
    }
  }

  /// The pointed candle's values (`ChartReadout`), or their skeleton while the bars load.
  @ViewBuilder private var readout: some View {
    if let plot {
      ChartReadout(plot: plot, pointer: pointer)
        .layoutPriority(-1)
    } else if loadingBars {
      // The readout's figures (time, open, high, low, close, volume) in its font.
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

  /// Whether the shown symbol's bars are being read (nothing of them is on screen yet).
  private var loadingBars: Bool {
    guard symbol != nil, plot == nil, chart.error == nil else { return false }
    return chart.loading || !chart.hasRead(timeframe: interval, range: range)
  }

  /// The day's change of the shown symbol at `price` from the previous close (`DayChange`), as
  /// Webull shows it; nil unless today's session is shown live and a screener listed the symbol
  /// today (the bars carry no previous close).
  private func dayChange(_ price: Double) -> Decimal? {
    guard model.isLive, showsDay, let symbol else { return nil }
    return DayChange.fraction(price: Money.decimal(price), previousClose: DayChange.previousClose(symbol, flow: model.flow))
  }

  /// Redrawn only when its symbols change: a status refresh rebuilt the open menu on iPadOS, which
  /// sent its list back to the top under the finger (Duo, 2026-11-26: a tap meant for ZNTH picked
  /// PRQX).
  private var symbolMenu: some View {
    SymbolMenu(symbol: symbol, symbols: symbols, pick: { picked = $0 }).equatable()
  }

  // MARK: Controls

  /// The range, interval and chart type chips with zoom, the live pill and the rail on the right;
  /// the study chips under them, wrapping in a narrow window.
  private var controls: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      // One row while it fits; in a narrow window the chips wrap onto a second row instead of
      // being squeezed into empty ovals.
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Tokens.Space.xs) {
          rangeChips.fixedSize()
          separator
          intervalChips.fixedSize()
          separator
          kindButton.fixedSize()
          Spacer(minLength: Tokens.Space.s)
          tools
        }
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
          HStack(spacing: Tokens.Space.xs) {
            rangeChips.fixedSize()
            separator
            intervalChips.fixedSize()
          }
          HStack(spacing: Tokens.Space.xs) {
            kindButton.fixedSize()
            Spacer(minLength: Tokens.Space.s)
            tools
          }
        }
      }
      indicatorToggles
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  /// Zoom, the decisions toggle and the live pill, at the right end of the controls.
  private var tools: some View {
    HStack(spacing: Tokens.Space.xs) {
      zoomButtons
      decisionsToggle
      // LIVE claims fresh bars: never while a read failed or the link to the bot is down.
      if model.isLive && showsDay && model.fetchError == nil && model.connectionState.failure == nil { livePill }
    }
    .fixedSize()
  }

  private var separator: some View {
    Rectangle()
      .fill(Palette.separatorStrong)
      .frame(width: Tokens.Stroke.thin, height: Self.separatorHeight)
      .padding(.horizontal, Tokens.Space.xs)
  }

  /// The range as the apps' segmented switch (`.u-seg.mac.fit` on the Chart board).
  private var rangeChips: some View {
    SegmentSwitch(options: ChartRange.offered.map { ($0, Text(Self.title($0))) }, selection: $range, fit: true)
      .tip(Text(L10n.Chart.rangeHelp))
      .accessibilityElement(children: .contain)
      .accessibilityLabel(Text(L10n.Chart.rangeLabel))
  }

  /// "Day", "5D", "1M": the range as charting apps name it.
  static func title(_ range: ChartRange) -> LocalizedStringResource {
    switch range {
    case .oneDay: L10n.Chart.rangeDay
    case .fiveDays: L10n.Chart.rangeFiveDays
    case .oneMonth: L10n.Chart.rangeOneMonth
    case .threeMonths: L10n.Chart.rangeThreeMonths
    case .oneYear: L10n.Chart.rangeOneYear
    case .fiveYears: L10n.Chart.rangeFiveYears
    }
  }

  /// The range's intervals to pick from; a range with one (a month: daily) shows it as the one
  /// selected chip.
  private var intervalChips: some View {
    HStack(spacing: Tokens.Space.xs) {
      ForEach(range.intervals) { item in
        Button { timeframe = item } label: { Text(Self.title(item)) }
          .buttonStyle(.chip(selected: interval == item))
      }
    }
    .tip(Text(L10n.Chart.timeframeHelp))
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(L10n.Chart.timeframeLabel))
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

  /// The chart type: a chip with the chosen type's drawing and name that opens the design's
  /// chart-type choice in a popover (`ChartKindSheet`), never a menu.
  private var kindButton: some View {
    Button {
      showsKinds = true
    } label: {
      HStack(spacing: Tokens.Space.xs) {
        DesignGlyphView(kind.glyph, side: Self.kindGlyphSide)
        Text(kind.title)
        Image(systemName: Self.menuSymbol)
          .imageScale(.small)
      }
    }
    .buttonStyle(.chip(selected: false))
    .tip(Text(ChartKindWords.title))
    .accessibilityLabel(Text(ChartKindWords.title))
    .accessibilityValue(Text(kind.title))
    .chartKindSheet(isPresented: $showsKinds, selection: $kind)
  }

  /// Side of the chart type's drawing on its chip, in points.
  static let kindGlyphSide: CGFloat = 14

  /// A chip showing one symbol, named for VoiceOver.
  private func chip(
    _ systemImage: String, title: LocalizedStringResource, selected: Bool = false, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) { Image(systemName: systemImage) }
      .buttonStyle(.chip(selected: selected))
      .accessibilityLabel(Text(title))
  }

  /// Lines over the price (the bot's own first, then the studies), then the panes below it, then
  /// the trade marks, each group named as in the design.
  private var indicatorToggles: some View {
    ChipFlow(spacing: Tokens.Space.xs) {
      caption(L10n.Chart.onPrice, help: L10n.Chart.onPriceHelp)
      Toggle(isOn: $showVWAP) { Text(L10n.Chart.vwap) }
        .tip(Text(L10n.Chart.vwapHelp))
      Toggle(isOn: $showFastEMA) { Text(L10n.Chart.ema(Indicators.fastEMAPeriod)) }
        .tip(Text(L10n.Chart.emaHelp(Indicators.fastEMAPeriod)))
      Toggle(isOn: $showSlowEMA) { Text(L10n.Chart.ema(Indicators.slowEMAPeriod)) }
        .tip(Text(L10n.Chart.emaHelp(Indicators.slowEMAPeriod)))
      Toggle(isOn: $showMovingAverages) { Text(L10n.Chart.movingAverageChip) }
        .tip(Text(L10n.Chart.movingAverageHelp))
      Toggle(isOn: $showBollinger) { Text(L10n.Chart.bollinger) }
        .tip(Text(L10n.Chart.bollingerHelp(Studies.bollingerPeriod)))
      separator
      caption(L10n.Chart.panes, help: L10n.Chart.panesHelp)
      Toggle(isOn: $showVolume) { Text(L10n.Chart.volume) }
      Toggle(isOn: $showATR) { Text(L10n.Chart.atrChip) }
        .tip(Text(L10n.Chart.atr(Indicators.atrPeriod)))
      Toggle(isOn: $showRSI) { Text(L10n.Chart.rsiChip) }
        .tip(Text(L10n.Chart.rsiHelp(Studies.rsiPeriod)))
      Toggle(isOn: $showMACD) { Text(L10n.Chart.macd) }
        .tip(Text(L10n.Chart.macdHelp(Studies.macdFast, Studies.macdSlow, Studies.macdSignal)))
      Toggle(isOn: $showStochastic) { Text(L10n.Chart.stochastic) }
        .tip(Text(L10n.Chart.stochasticHelp(Studies.stochasticPeriod, Studies.stochasticSmoothing)))
      Toggle(isOn: $showOBV) { Text(L10n.Chart.obv) }
        .tip(Text(L10n.Chart.obvHelp))
      separator
      Toggle(isOn: $showMarks) { Text(L10n.Chart.tradesChip) }
        .tip(Text(L10n.Chart.tradesChipHelp))
        .disabled(!showsDay)
    }
    .toggleStyle(.chip)
  }

  /// A group's name in the study chips ("ON PRICE", "PANES").
  private func caption(_ title: LocalizedStringResource, help: LocalizedStringResource) -> some View {
    Text(title)
      .textCase(.uppercase)
      .font(Tokens.Typography.annotationBold)
      .tracking(Tokens.Typography.labelTracking)
      .foregroundStyle(Palette.textQuaternary)
      .padding(.trailing, Tokens.Space.xxs)
      .tip(Text(help))
  }

  private var zoomButtons: some View {
    HStack(spacing: Tokens.Space.xs) {
      chip(Self.zoomOutSymbol, title: L10n.Chart.zoomOut) { viewport.zoomOut(total: candleCount) }
        .keyboardShortcut(Viewport.zoomOutKey, modifiers: .command)
        .tip(Text(L10n.Chart.zoomOutHelp))
        .disabled(viewport.shown(total: candleCount) == nil)
      chip(Self.zoomInSymbol, title: L10n.Chart.zoomIn) { viewport.zoomIn(total: candleCount) }
        .keyboardShortcut(Viewport.zoomInKey, modifiers: .command)
        .tip(Text(L10n.Chart.zoomInHelp))
        .disabled(!viewport.canZoomIn(total: candleCount))
      chip(Self.fitSymbol, title: L10n.Chart.fit) { viewport.fit() }
        .keyboardShortcut(Viewport.fitKey, modifiers: .command)
        .tip(Text(L10n.Chart.fitHelp))
        .disabled(!viewport.canFit(total: candleCount))
    }
    .disabled(candleCount == 0)
  }

  /// "scroll history": a slider over the candles that moves the zoomed window; at the newest
  /// candles (and disabled) while the whole range is shown.
  private var historyScroller: some View {
    let total = candleCount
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
            viewport.position = Int(value) >= Int(last) ? nil : plot.candles[Int(value)].start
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

  /// The shown bars or range as candles and lines; built once per new read, range or interval
  /// (ChartModel).
  /// On a recorded day a range beyond one day ends on that day, not today.
  private var plot: ChartPlot? {
    chart.plot(timeframe: interval, range: range, today: todaySession, through: model.isLive ? nil : model.shownDay)
  }

  /// Today's session from the calendar (GET /jobs) while the shown day is today: the Day chart
  /// keeps the rest of the day to the extended close (mockup v113).
  private var todaySession: SessionSpan? {
    guard model.isLive, let session = model.jobs?.session, session.day == model.shownDay else { return nil }
    return SessionSpan(session)
  }

  private var candleCount: Int { plot?.candles.count ?? 0 }

  /// Whether the trades, levels and decisions are drawn: one day only, while TRADES is on.
  private var marked: Bool { showsDay && showMarks }

  @ViewBuilder private var content: some View {
    if let symbol, let plot {
      CandleChart(
        plot: plot,
        lines: ChartLines(
          kind: kind, vwap: showVWAP, fastEMA: showFastEMA, slowEMA: showSlowEMA,
          movingAverages: showMovingAverages, bollinger: showBollinger, volume: showVolume,
          macd: showMACD, rsi: showRSI, stochastic: showStochastic, obv: showOBV, atr: showATR),
        marks: marked ? ChartMarkers.marks(trades: model.shownTrades.filter { $0.symbol == symbol },
          place: plot.drawnTime) : [],
        // The position's lines start at its entry minute: on one day only, as its trades.
        levels: marked ? ChartMarkers.levels(position: model.positions.first { $0.id == symbol },
          place: plot.drawnTime) : [],
        decisions: marked
          ? ChartMarkers.decisionMarks(decisions: chart.decisions?.decisions ?? [], real: plot.real,
            place: plot.drawnTime) : [],
        // Only the shown live day and intraday ranges reaching today still change.
        live: model.isLive && (showsDay || interval.isIntraday),
        livePrice: livePrice,
        closesAt: chart.formingClosesAt(plot), botClockOffset: model.botClockOffset,
        viewport: $viewport, pointer: pointer, closePane: { close($0) })
        // The bot's status arrives every few seconds and redraws this screen; the chart itself
        // only when what it draws changed.
        .equatable()
        .id(ChartID(symbol: symbol, day: model.shownDay, timeframe: interval, range: range))
        .tourTarget(.chart)
    } else if symbol == nil && model.connectionState.isNeverConnected {
      // Nothing was ever read: not "nothing to chart", which says the day is empty.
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

  /// Study panes enabled (volume, MACD, RSI, stochastic, OBV, ATR).
  private var studyCount: Int {
    [showVolume, showMACD, showRSI, showStochastic, showOBV, showATR].filter { $0 }.count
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
  private func inSlot<Shown: View>(@ViewBuilder _ state: () -> Shown) -> some View {
    LoadingChart(caption: L10n.Common.loading, studies: studyCount)
      .hidden()
      .accessibilityHidden(true)
      .overlay { state() }
  }

  private func empty(_ title: LocalizedStringResource, detail: LocalizedStringResource, symbol: String) -> some View {
    ContentUnavailableView {
      Label { Text(title) } icon: { Image(systemName: symbol) }
    } description: {
      Text(detail)
    }
  }
}

/// The chart while its bars load (mockup v102, loader E): the price pane's grid, a faint candle
/// silhouette that builds in left to right, its price axis, every enabled study pane, and the
/// time axis, as skeleton in the very panes the chart will take (`PaneStack`); "Loading ABCD · 1 min bars" in its top left. The toolbar
/// above stays live.
private struct LoadingChart: View {
  let caption: LocalizedStringResource
  /// Study panes enabled (volume, MACD, RSI, stochastic, OBV, ATR).
  let studies: Int

  /// The silhouette's candles and the price pane's grid lines across and down, as the board's.
  static let candles = 60
  static let rows = 6
  static let columns = 7
  /// Width of the price axis beside the plot, as the chart's.
  static let axis = CandleChart.axisLabelWidth + Tokens.Space.s

  var body: some View {
    Skeleton(nil) {
      PaneStack {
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
private struct ChartID: Hashable {
  let symbol: String
  let day: WireDate
  let timeframe: Timeframe
  let range: ChartRange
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
