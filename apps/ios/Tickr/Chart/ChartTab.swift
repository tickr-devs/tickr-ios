import SwiftUI
import TickrDesign
import TickrKit

/// The Chart tab: one symbol's candles on one recorded day, with the bot's indicator lines, its
/// entry, exit and stop, and the day's trades: the day picked on Home (board PHomeHeader). Pick the
/// symbol with the chips, the period under the chart (above it at an accessibility text size);
/// touch and hold the chart for a candle.
/// In landscape (mockup page p-landchart, variant A) the same one column with the chart across the
/// whole width, its price pane as tall as the screen allows; the chart's controls are behind one
/// button in the top bar, in a sheet, and the day's cards follow under the chart.
struct ChartTab: View {
  /// In landscape: the price pane's height, in points, until the screen's landscape height is
  /// measured; then `LandscapeFit` sizes it so the symbols and the whole chart card show between
  /// the bars.
  static let compactPriceHeight: CGFloat = 200
  /// In landscape: the price pane is never shorter than this, in points, however little room the
  /// screen leaves (the largest text sizes); the card then scrolls.
  static let compactPriceMinimum: CGFloat = 120
  /// The scroll content's coordinate space, where the chart card's bottom is measured.
  nonisolated static let contentSpace = "chart.content"

  @Environment(AppModel.self) private var app
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @Environment(\.dynamicTypeSize) private var typeSize
  @State private var chart = Container.shared.chartModel()
  @State private var lines = CandleChart.Lines(kept: .standard)
  @State private var viewport = ChartViewport()
  /// The chart's controls are open in their sheet (landscape only).
  @State private var showsOptions = false
  /// The scroll view's visible height between its bars in landscape, in points; nil until the
  /// scroll view has been measured in landscape.
  @State private var landscapeVisible: CGFloat?
  /// The symbols' bottom edge in the scroll content, in points, by orientation (true: landscape);
  /// the two differ only at a text size above the landscape cap (`barTextLimit`), where only the
  /// orientation shown has an entry.
  @State private var chipsBottoms: [Bool: CGFloat] = [:]
  /// The chart card's height less its price pane, in points; nil until measured.
  @State private var cardChrome: CGFloat?

  /// Everything above the price pane's bottom edge that is not the pane (the top margin, the
  /// symbols, the card's padding, readout and legend) plus everything under it in the card (the
  /// study panes, the time axis), in points; nil until measured. Counted from the symbols down,
  /// so the controls standing above the chart at an accessibility text size are left out. The
  /// symbols as measured in this orientation, else in the other: the same up to the landscape
  /// text cap, so a turn lays the chart out once.
  private var chartChrome: CGFloat? {
    guard let chipsBottom = chipsBottoms[compactHeight] ?? chipsBottoms[!compactHeight], let cardChrome else {
      return nil
    }
    return chipsBottom + Tokens.Space.m + cardChrome
  }

  /// The largest text of the symbol bar and the symbols: in landscape the chart's own cap, so at
  /// an accessibility size they leave the price pane room on the short screen.
  private var barTextLimit: DynamicTypeSize { compactHeight ? CandleChart.largestText : .accessibility5 }

  /// An iPhone in landscape.
  private var compactHeight: Bool { verticalSizeClass == .compact }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        ConnectionPrompt()
        if let url = app.connection.url {
          content(url)
        }
      }
      // The design's gap between the top bar and the symbol chips: without it the chips sat
      // right under the bar's glass.
      .padding(.top, Tokens.Space.m)
      .padding(.horizontal, Tokens.Space.l)
      .padding(.bottom, Tokens.Space.xl)
      .coordinateSpace(.named(Self.contentSpace))
    }
    // Only a size measured in landscape and landscape-shaped (wider than tall) is kept: the
    // sizes a turn reports on its way (a portrait one late in a turn to landscape, a wide one
    // early in a turn to portrait) never size the landscape chart, so a later turn lays it out
    // once, at its height. Whole points, so a fraction's rounding never lays it out again.
    .onScrollGeometryChange(for: CGSize.self) { $0.containerSize } action: { _, size in
      let height = size.height.rounded(.down)
      if compactHeight, size.width > size.height, height > .zero, height != landscapeVisible {
        landscapeVisible = height
      }
    }
    // In landscape the chart is fitted to the visible height and keeps room for the chevron under
    // its card: a strip's height would come out of the chart.
    .scrollEdgeHints(strip: !compactHeight)
    .scrollContentBackground(.hidden)
    .background(TickrBackground())
    // The screen starts with the symbol: no system bar, so the day bar sits right under the
    // status bar (the tab's name stays for VoiceOver). The chart follows the day live, and a
    // vertical pull would compete with the chart's own drags, so there is no pull-to-refresh.
    .tabRoot(.chart)
    .onChange(of: lines) { _, chosen in chosen.keep(in: .standard) }
    .toolbarVisibility(.hidden, for: .navigationBar)
    // The symbol and the day stay on top as the screen's own bar, right under the status bar.
    .safeAreaBar(edge: .top) {
      if app.connection.url != nil, showsBoard {
        DayBar(chart: chart, options: openOptions)
          .dynamicTypeSize(...barTextLimit)
          .padding(.horizontal, Tokens.Space.m)
          .padding(.vertical, Tokens.Space.s)
          // On Liquid Glass, as the system's own bars: the chart scrolling under it never shows
          // through the symbol and its price.
          .glassEffect(.regular, in: .rect(cornerRadius: Tokens.Radius.large))
          // In an iPad window (Stage Manager, a narrow window shows this layout) the window
          // controls sit in the top leading corner: the bar moves past them and narrows to fit.
          // On iPhone there are no controls and nothing moves.
          .containerCornerOffset(.leading, sizeToFit: true)
          .padding(.horizontal, Tokens.Space.s)
      }
    }
    .sheet(isPresented: $showsOptions) {
      let shown = $showsOptions
      CardSheet(title: ChartText.options, subtitle: nil, close: { shown.wrappedValue = false }, rows: {
        ChartControls(chart: chart, series: drawn, lines: $lines, viewport: $viewport)
      })
    }
    // Back in portrait the controls stand with the chart again.
    .onChange(of: compactHeight) { _, compact in
      if !compact { showsOptions = false }
    }
    .task(id: app.connection.url) {
      guard let url = app.connection.url else { return }
      await chart.load(url, preferring: app.selectedSymbol ?? app.status?.positions.first?.symbol)
    }
    // The symbol shown is the app's selected one, so the iPad and the unfolded Duo's Mac screens
    // open on it after a resize or a fold (`AdaptiveRoot`).
    .onChange(of: chart.symbol) { _, symbol in
      if let symbol, app.selectedSymbol != symbol { app.selectedSymbol = symbol }
    }
    // The app's one shown day: another tab's pick shows here.
    .task(id: app.shownDay) {
      guard let url = app.connection.url else { return }
      await chart.follow(url)
    }
    // Back from a cut: what was chosen or failed while the link was down is read at once.
    .onChange(of: app.connectionState.failure == nil) { _, up in
      guard up, let url = app.connection.url else { return }
      Task { await chart.recover(url) }
    }
    .task(id: liveKey) { await followToday() }
    .task(id: rangeKey) { await followRange() }
    .task(id: liveMinutesKey) {
      if let url = app.connection.url { await chart.followLiveMinutes(url) } else { chart.forgetLiveMinutes() }
    }
    // Scrolled back to within a screen of the first candle (never while fitted, which shows them
    // all): the page before it is read and put in front, beyond one day.
    .onChange(of: viewport.scroll) {
      guard chart.hasOlder, !viewport.isFitted, let drawn, viewport.nearsStart(drawn), let url = app.connection.url
      else { return }
      Task { await chart.loadOlder(url) }
    }
  }

  /// One layout from the first read on (no jerky loaders): the bar, the symbol
  /// chips, the chart, its controls and the day's cards keep their places while the days, the
  /// day and its bars load, each piece as skeleton in its own size until it is read; nothing
  /// moves or blinks when the data arrives, and a re-read keeps what is shown.
  @ViewBuilder
  private func content(_ url: URL) -> some View {
    switch chart.phase {
    case .failed(let cause):
      // Plain words, the cause behind Details; while the link is down the card waits calmly and
      // the connection banner above speaks (and retries) for every screen.
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        ReadFailureNote(ChartText.failedTitle, detail: cause)
        if app.connectionState.failure == nil {
          Button { Task { await chart.load(url, preferring: chart.symbol) } } label: { Text(ChartText.retry) }
            .buttonStyle(.action(.secondary, size: .compact))
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Tokens.Space.l)
      .tickrCard()
    case .loaded where chart.days.isEmpty:
      ContentUnavailableView {
        Label { Text(ChartText.noDaysTitle) } icon: { Image(systemName: "calendar.badge.clock") }
      } description: {
        Text(ChartText.noDaysBody)
      }
    default:
      board(url)
    }
  }

  /// The chart and everything around it, loading or read, in one column: the symbols, the chart
  /// right under them, its period row with the chart type and the chart tools under the chart
  /// (above it at an accessibility text size, in landscape in the top bar's sheet instead), then
  /// why the bot acted and the day's trades. The column is the same in both
  /// orientations, so turning the phone resizes the chart instead of building it again (which
  /// also kept its zoom).
  private func board(_ url: URL) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      SymbolChips(chart: chart, url: url, loading: chart.day == nil && showsBoard)
        .dynamicTypeSize(...barTextLimit)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.contentSpace)).maxY } action: { measured in
          // Up to the landscape cap both orientations lay the symbols out alike, so the measure
          // stands for both; above it the other orientation's entry is dropped until it measures
          // again (a measure fires only on a change, and a stale entry would never be replaced).
          let bottom = measured.rounded(.up)
          let both = typeSize <= CandleChart.largestText
          let next: [Bool: CGFloat] = both ? [true: bottom, false: bottom] : [compactHeight: bottom]
          if next != chipsBottoms { chipsBottoms = next }
        }
      // At the largest text sizes the controls' rows grow tall and the chart fills the screen:
      // above the chart they stay on the first screen instead of under the tab bar.
      if controlsAbove {
        ChartControls(chart: chart, series: drawn, lines: $lines, viewport: $viewport)
      }
      // While the link is down the chart and the day's cards dim as every other screen's figures;
      // the symbols and the controls stay as they are, still usable (as Activity's pane picker).
      chartSlot
        .linkDownDimmed()
      // The controls stay live while the bars load, as on the Mac: another period
      // never takes them away and back.
      if !compactHeight && !controlsAbove {
        ChartControls(chart: chart, series: drawn, lines: $lines, viewport: $viewport)
      }
      dayCards
        .linkDownDimmed()
    }
  }

  /// The chart's controls stand above it: at an accessibility text size, except on an iPhone in
  /// landscape (whose controls are in the top bar's sheet).
  private var controlsAbove: Bool { !compactHeight && typeSize.isAccessibilitySize }

  /// The chart, or the skeleton standing in the chart's own card, its size.
  private var chartSlot: some View {
    // Everything drawn with the candles is read here, with them. The slot builds its content in
    // its own update, which the model's next times or studies also start: read in there, they
    // would meet the candles this screen last passed, another day's when the tour swaps the bot's
    // day for the demo day, and the chart would draw one day's candles on another day's axis.
    // The bot's trades, position and strategy marks belong to the chosen day: on a longer range
    // they stay off it.
    let oneDay = chart.range == .oneDay
    let times = chart.times, studies = chart.studies, readoutShapes = chart.readoutShapes, atr = chart.atr
    let trades = oneDay ? chart.trades : [], position = oneDay ? chart.openPosition : nil
    let events = oneDay ? chart.events : [], livePrice = oneDay ? chart.livePrice : nil
    let closesAt = chart.formingClosesAt, botClockOffset = app.botClockOffset
    return LoadingSlot(drawn) { series in
      CandleChart(series: series, times: times, studies: studies, readoutShapes: readoutShapes,
        atr: atr, trades: trades, position: position, events: events, lines: lines,
        livePrice: livePrice, viewport: $viewport, closesAt: closesAt, botClockOffset: botClockOffset,
        plotHeight: priceHeight, closePane: { lines.remove($0) })
        // Its panes have a fixed height: past this size the scale's tags and legends would
        // cover each other and the candles.
        .dynamicTypeSize(...CandleChart.largestText)
    } placeholder: {
      notDrawn
    }
    // The card's height less the pane's height this very layout used: the card's chrome,
    // whatever the pane's height and whatever stands above the card.
    .onGeometryChange(for: CGFloat.self) { [plot = priceHeight] in
      $0.size.height - plot
    } action: { measured in
      // Whole points: the measure differs in its last bits from one layout to the next, which
      // laid the chart out again each time.
      let chrome = measured.rounded(.up)
      if chrome != cardChrome { cardChrome = chrome }
    }
    .tourTarget(.chart)
  }

  /// Why the bot acted on the symbol, then its trades of the day.
  @ViewBuilder
  private var dayCards: some View {
    if chart.symbol != nil {
      DecisionsCard(decisions: chart.shownDecisions, failure: chart.shownDecisionsFailure)
    }
    if chart.day != nil {
      DayTrades(symbol: chart.symbol, trades: chart.trades, position: chart.openPosition)
    }
  }

  /// Opens the controls' sheet; nil in portrait, where they stand with the chart (above it at an
  /// accessibility text size).
  private var openOptions: (@MainActor () -> Void)? {
    guard compactHeight else { return nil }
    return { showsOptions = true }
  }

  /// The price pane's height: in landscape the height between the bars that the symbols and the
  /// rest of the card leave, with room for the scroll chevron under the card (`LandscapeFit`).
  /// A pure function of what was measured, so a turn of the phone lays the chart out once.
  private var priceHeight: CGFloat {
    guard compactHeight else { return CandleChart.priceHeight }
    guard let landscapeVisible, let chartChrome else { return Self.compactPriceHeight }
    return LandscapeFit.plot(visible: landscapeVisible, chrome: chartChrome,
      reserve: Tokens.Scroll.capsuleHeight + Tokens.Space.s, minimum: Self.compactPriceMinimum)
  }

  /// The candles on screen, nil while there are none to draw.
  private var drawn: ChartSeries? {
    guard let series = chart.series, !series.candles.isEmpty else { return nil }
    return series
  }

  /// What stands in the chart's place while no candle is drawn: the loading chart while bars are
  /// on their way (after a short grace, so a quick answer swaps in with no loader frame), else why
  /// there are none, in the same place at the loading chart's very size, so nothing under the
  /// chart moves between candles, loading and these states.
  @ViewBuilder
  private var notDrawn: some View {
    if let failure = chart.range == .oneDay ? chart.barsFailure : chart.rangeFailure {
      inSlot { UnavailableState(ChartText.barsUnavailable, message: ChartText.candlesUnavailable, cause: failure) }
    } else if chart.range != .oneDay, let answer = chart.rangeChart, answer.symbol == chart.symbol,
      answer.range == chart.range, answer.interval == chart.timeframe {
      inSlot {
        ContentUnavailableView {
          Label { Text(ChartText.noBarsTitle) } icon: { Image(systemName: "chart.bar.xaxis") }
        } description: {
          if let cause = answer.causeText {
            Text(ChartText.noCandles(cause))
          } else {
            Text(ChartText.noCandlesPlain)
          }
        }
      }
    } else if chart.range == .oneDay, !barsAwaited {
      inSlot {
        ContentUnavailableView {
          Label { Text(ChartText.noBarsTitle) } icon: { Image(systemName: "chart.bar.xaxis") }
        } description: {
          Text(ChartText.noBarsBody)
        }
      }
    } else {
      AfterGrace { loadingView }
    }
  }

  /// `state` centred in the chart's slot: the loading chart's size, which is the chart's.
  private func inSlot<Shown: View>(@ViewBuilder _ state: () -> Shown) -> some View {
    loadingView
      .hidden()
      .accessibilityHidden(true)
      .overlay { state() }
  }

  /// One day's bars are still on their way: the days or the day are being read, today was read in
  /// another interval, or the bars read last are another symbol's.
  private var barsAwaited: Bool {
    switch chart.phase {
    case .idle, .loading: true
    case .failed: false
    case .loaded: chart.needsTodayRead || (chart.symbol != nil && !chart.holdsDayBars)
    }
  }

  /// Whether the board (bar, chips, chart) is on screen: from the first read on, unless it
  /// failed or no day is recorded.
  private var showsBoard: Bool {
    switch chart.phase {
    case .failed: false
    case .loaded: !chart.days.isEmpty
    case .idle, .loading: true
    }
  }

  /// The chart while its bars load (mockup v102, loader E): the chart's own card with the price
  /// pane's grid, a faint candle silhouette that builds in left to right with its volume, the
  /// price and time axes, and every enabled study pane, as skeleton in the chart's own sizes;
  /// "Loading ABCD · 1 min bars" on the readout's line. Nothing real until the bars are read.
  private var loadingView: some View {
    LoadingChart(
      caption: chart.symbol.map {
        ChartText.loadingBars($0, interval: String(localized: ChartFormat.title(chart.timeframe)))
      } ?? L10n.Common.loading,
      lines: lines, timeframe: chart.timeframe, plotHeight: priceHeight)
  }

  /// Changes whenever a different chart is on screen, restarting the reload loop.
  private var liveKey: LiveKey {
    LiveKey(day: chart.selectedDay, symbol: chart.symbol, isToday: chart.isToday, timeframe: chart.timeframe)
  }

  /// Changes whenever the chart starts or stops taking the newest minutes, or of another symbol.
  private var liveMinutesKey: LiveMinutesKey {
    LiveMinutesKey(url: app.connection.url, symbol: chart.symbol, takes: chart.takesLiveMinutes)
  }

  private struct LiveMinutesKey: Hashable {
    let url: URL?
    let symbol: String?
    let takes: Bool
  }

  /// Changes whenever another symbol, range or interval beyond one day is chosen.
  private var rangeKey: RangeKey {
    RangeKey(url: app.connection.url, symbol: chart.symbol, range: chart.range, timeframe: chart.timeframe)
  }

  private struct RangeKey: Hashable {
    let url: URL?
    let symbol: String?
    let range: ChartRange
    let timeframe: Timeframe
  }

  /// Read the candles of a range beyond one day; while they are intraday (five sessions), read
  /// them again now and then so today's last candle stays current.
  private func followRange() async {
    guard chart.range != .oneDay, let url = app.connection.url else { return }
    repeat {
      await chart.loadRange(url)
      guard chart.timeframe.isIntraday else { return }
      try? await Task.sleep(for: .seconds(ChartModel.rangeReloadSeconds))
    } while !Task.isCancelled
  }

  private struct LiveKey: Hashable {
    let day: WireDate?
    let symbol: String?
    let isToday: Bool
    /// Today's market data is read in the chosen interval: another one is read again.
    let timeframe: Timeframe
  }

  /// While today's chart is on screen, reload it so the last candle stays current: market data
  /// at its own pace, the capture at the bars'.
  private func followToday() async {
    if chart.isToday, chart.needsTodayRead, let url = app.connection.url { await chart.reloadBars(url) }
    while chart.isToday, !Task.isCancelled {
      try? await Task.sleep(for: .seconds(chart.todayReloadSeconds))
      guard !Task.isCancelled, let url = app.connection.url else { return }
      await chart.reloadBars(url)
    }
  }
}

/// The screen's top bar as on the design (IOS2Chart): the symbol with its last price and the day's
/// change on one row, "● Live" under it while the day is today, and the day's high, low and volume.
/// The day is picked on Home only (board PHomeHeader). At large text sizes the price goes under the
/// symbol. In landscape a button at the bar's end opens the chart's controls.
private struct DayBar: View {
  /// The controls button's glyph (the board's sliders).
  static let optionsSymbol = "slider.horizontal.3"

  @Environment(AppModel.self) private var app
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.readFailureContext) private var readContext
  let chart: ChartModel
  /// Opens the chart's controls; nil where they stand under the chart (portrait).
  let options: (@MainActor () -> Void)?

  var body: some View {
    // One row while it fits; at the largest text sizes the buttons flow onto a line of their own
    // under the symbol and its quote, so the price never breaks inside its number. Where only the
    // change's period is too long for the row ("desde el 1 dic 2025"), it moves beside "● Live" and
    // the day's figures stay.
    ViewThatFits(in: .horizontal) {
      row(periodUnder: false)
      row(periodUnder: true)
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        heading(periodUnder: false)
        ChipFlow(spacing: Tokens.Space.s) { controls }
      }
    }
  }

  private func row(periodUnder: Bool) -> some View {
    HStack(alignment: .center, spacing: Tokens.Space.s) {
      heading(periodUnder: periodUnder)
      Spacer(minLength: 0)
      if !typeSize.stacksRows, !symbolless { dayStats }
      controls
    }
  }

  /// The day is read and no symbol has bars on it: the bar names the day instead of standing as
  /// skeleton forever.
  private var symbolless: Bool { chart.phase == .loaded && chart.symbol == nil }

  /// The symbol over its quote, and "● Live" on today while the link is up; the day alone on a
  /// day without symbols.
  @ViewBuilder
  private func heading(periodUnder: Bool) -> some View {
    if symbolless, let day = chart.selectedDay {
      Text(verbatim: DayText.day(day.noonInNewYork))
        .font(Tokens.Typography.metric)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
    } else {
      symbolHeading(periodUnder: periodUnder)
    }
  }

  private func symbolHeading(periodUnder: Bool) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      RowStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        // While the day loads every piece stands as skeleton in its own size (sample values
        // laid out, not drawn), so the bar never changes height when the bars arrive.
        Text(verbatim: chart.symbol ?? SkeletonSample.symbol)
          .font(Tokens.Typography.metric)
          .foregroundStyle(Palette.textPrimary)
          .fixedSize()
          .skeleton(chart.symbol == nil, .value)
        quote(saysPeriod: !periodUnder)
      }
      // Never "Live" while the link to the bot is down: the price then stands still, and the
      // header's connection state says why.
      let saysLive = chart.isToday && readContext?.connectionDown != true
      if saysLive || periodUnder {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          // It keeps its place while no candle is drawn or the price stands still, so the chart under
          // the bar never moves: nothing on screen is live then.
          if saysLive {
            if drawnCandles == nil || !chart.followsLive { live.hidden() } else { live }
          }
          if periodUnder, let quoted { period(quoted.change) }
        }
      }
    }
  }

  /// The controls button and, on the demo day, its badge.
  @ViewBuilder
  private var controls: some View {
    if let options {
      Button(action: options) {
        Image(systemName: Self.optionsSymbol)
      }
      .buttonStyle(DayButtonStyle())
      .accessibilityLabel(Text(ChartText.options))
      .accessibilityIdentifier(AccessibilityID.chartOptions)
    }
    // The screen's own bar stands in for the title row: the demo day's badge ends it, as on
    // every other screen (`ScreenBar`).
    if app.connection.showsDemo {
      EnvironmentBadge.demoDay
    }
  }

  /// "● Live" while the shown day is today: one pulse per new minute bar of the shown symbol (a
  /// real read), still in between.
  private var live: some View {
    HStack(spacing: Tokens.Space.xs) {
      PulseDot(Palette.accent, size: Tokens.Size.dotSmall, event: chart.series?.candles.last?.start)
      Text(ChartText.live)
    }
    .font(Tokens.Typography.annotation)
    .foregroundStyle(Palette.textTertiary)
    .fixedSize()
  }

  /// The shown candles' high, low and volume, small and dim at the bar's end, as on the design.
  private var dayStats: some View {
    let candles = drawnCandles ?? []
    let loading = drawnCandles == nil
    // Sample figures while loading: laid out for their size, drawn as skeleton lines.
    let high = candles.map(\.high).max() ?? SkeletonSample.price
    let low = candles.map(\.low).min() ?? SkeletonSample.price
    let volume = loading ? SkeletonSample.volume : candles.map(\.volume).reduce(0, +)
    let rows: [(LocalizedStringResource, String)] = [(ChartText.highShort, Money.price(high)),
      (ChartText.lowShort, Money.price(low)), (ChartText.volumeShort, Volume.compact(volume))]
    return Grid(alignment: .trailing, horizontalSpacing: Tokens.Space.xs, verticalSpacing: 0) {
      ForEach(rows.indices, id: \.self) { index in
        GridRow {
          Text(rows[index].0).foregroundStyle(Palette.textQuaternary).skeleton(loading)
          Text(verbatim: rows[index].1).foregroundStyle(Palette.textSecondary).skeleton(loading)
        }
      }
    }
    .font(Tokens.Typography.annotation)
    .fixedSize()
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(ChartText.dayStats(rows[0].1, rows[1].1, rows[2].1)))
    .accessibilityHidden(loading)
  }

  /// The candles on screen, nil while none are drawn yet.
  private var drawnCandles: [Candle]? {
    guard let candles = chart.series?.candles, !candles.isEmpty else { return nil }
    return candles
  }

  /// The last price and its change; nil while no candle is drawn.
  private var quoted: (price: Double, change: ChartChange?)? {
    guard let candles = drawnCandles, let first = candles.first, let last = candles.last else { return nil }
    let price = chart.headerPrice(close: last.close)
    let day = chart.range == .oneDay
      ? DayChange.fraction(price: Money.decimal(price), previousClose: chart.previousClose) : nil
    return (price, ChartChange(price: price, first: first, day: day, oneDay: chart.range == .oneDay))
  }

  /// The time the change covers ("today", "since Jun 22").
  @ViewBuilder
  private func period(_ change: ChartChange?) -> some View {
    if let change {
      Text(change.words())
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize()
    }
  }

  /// The last price, its change and, with `saysPeriod`, the time that change covers.
  @ViewBuilder
  private func quote(saysPeriod: Bool) -> some View {
    if let (price, change) = quoted {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        Text(verbatim: Money.price(price))
          .font(Tokens.Typography.figure)
          .contentTransition(.numericText(value: price))
        if let change {
          Text(verbatim: Percent.signed(fraction: change.fraction))
            .font(Tokens.Typography.captionMono)
        }
      }
      .fixedSize()
      .foregroundStyle(Palette.result(change?.fraction ?? 0))
      .accessibilityElement(children: .combine)
      // At the largest text sizes the words take their own line (`RowStack`).
      if saysPeriod { period(change) }
    } else {
      // The price and change in their own fonts, as skeleton: the same height and place.
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        Text(verbatim: Money.price(SkeletonSample.price))
          .font(Tokens.Typography.figure)
          .skeleton(true, .value)
        Text(verbatim: Percent.signed(fraction: SkeletonSample.change))
          .font(Tokens.Typography.captionMono)
          .skeleton(true)
      }
      .fixedSize()
      if saysPeriod {
        Text(ChartChange.todayWords)
          .font(Tokens.Typography.caption)
          .fixedSize()
          .skeleton(true)
      }
    }
  }
}

/// One chip per symbol with captured bars that day, open positions first: a pulsing dot marks an
/// open position, a plain dot a symbol the bot traded.
private struct SymbolChips: View {
  @Environment(AppModel.self) private var app
  let chart: ChartModel
  let url: URL
  /// The day is being read: chips of the real size stand as skeleton pills.
  var loading = false

  /// Skeleton chips while the day loads.
  static let skeletonChips = 4

  var body: some View {
    if loading {
      HStack(spacing: Tokens.Space.s) {
        ForEach(0..<Self.skeletonChips, id: \.self) { _ in
          // A real chip with a sample symbol, laid out for its size and drawn as a pill.
          Text(verbatim: SkeletonSample.symbol)
            .chipFace(selected: false)
            .skeleton(true, .fill)
        }
      }
      .accessibilityHidden(true)
    } else {
      chipRow
    }
  }

  private var chipRow: some View {
    // The chosen symbol stays in view: when the chart opens, and when the symbol or the range
    // changes (the row was left scrolled to its start, the chosen chip off screen).
    ScrollViewReader { proxy in
      chips
        .onAppear { reveal(proxy, animated: false) }
        .onChange(of: chart.symbol) { reveal(proxy, animated: true) }
        .onChange(of: chart.range) { reveal(proxy, animated: false) }
        .onChange(of: chart.symbols) { reveal(proxy, animated: false) }
    }
    .sensoryFeedback(.selection, trigger: chart.symbol)
  }

  /// The open position on `symbol` as the status reports it: its quantity and its stop.
  private func positionEvent(_ symbol: String) -> AnyHashable? {
    guard let position = app.status?.positions.first(where: { $0.symbol == symbol }) else { return nil }
    return AnyHashable([AnyHashable(position.quantity.text), AnyHashable(position.stop.state),
      AnyHashable(position.stop.price)])
  }

  private func reveal(_ proxy: ScrollViewProxy, animated: Bool) {
    guard let symbol = chart.symbol else { return }
    withAnimation(animated ? Tokens.Motion.quick : nil) { proxy.scrollTo(symbol, anchor: .center) }
  }

  private var chips: some View {
    // A day lists well over a thousand symbols with bars: only the chips in view are built (lazy),
    // and the open and traded sets are made once per update, not searched per chip.
    let open = Set(chart.openSymbols)
    let traded = Set(chart.day?.trades.map(\.symbol) ?? [])
    return ScrollView(.horizontal) {
      LazyHStack(spacing: Tokens.Space.s) {
        ForEach(chart.symbols, id: \.self) { symbol in
          chip(symbol, open: open.contains(symbol), traded: traded.contains(symbol))
        }
      }
    }
    .withoutScrollIndicators()
  }

  private func chip(_ symbol: String, open: Bool, traded: Bool) -> some View {
    let selected = symbol == chart.symbol
    return Button {
      Task { await chart.show(symbol: symbol, from: url) }
    } label: {
      // As on the design, one dot after the symbol: teal for an open position (pulsing only
      // while the status saying so is current), the chip's ink for a symbol the bot traded.
      HStack(spacing: Tokens.Space.xs) {
        Text(symbol)
        if open {
          // One pulse when the position changes at the broker: filled, stop placed or
          // verified, quantity changed; still in between.
          PulseDot(Palette.accent, size: Tokens.Size.dotSmall, pulsing: app.response?.stale == false,
            event: positionEvent(symbol))
            .accessibilityLabel(Text(ChartText.openPosition))
        } else if traded {
          Circle()
            .fill(selected ? Palette.infoText : Palette.textSecondary)
            .frame(width: Tokens.Size.dotSmall, height: Tokens.Size.dotSmall)
            .accessibilityLabel(Text(ChartText.traded))
        }
      }
    }
    .buttonStyle(.chip(selected: selected))
  }
}

/// The design's period row (minutes per candle, then Day, Week, Month, Qtr), then the chart type
/// and the chart tools as round buttons at its end. Zoom is the pinch; the way back to the newest
/// candle and every line the chart draws are in the tools.
private struct ChartControls: View {
  let chart: ChartModel
  /// The drawn candles; nil while they load, when Back to live waits.
  let series: ChartSeries?
  @Binding var lines: CandleChart.Lines
  @Binding var viewport: ChartViewport
  /// The minutes per candle, the chart-type choice and the chart tools are open.
  @State private var showsMinutes = false
  @State private var showsKinds = false
  @State private var showsTools = false

  var body: some View {
    // On one line at the phone's width; when it does not fit (large text) the periods wrap and
    // the round buttons take the line under them. Nothing scrolls sideways.
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.s) {
        HStack(spacing: Tokens.Space.s) { periodChips }
          .fixedSize()
        Spacer(minLength: 0)
        roundButtons
      }
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        ChipFlow(spacing: Tokens.Space.s) { periodChips }
        roundButtons
      }
    }
    .foregroundStyle(Palette.infoText)
    .sensoryFeedback(.selection, trigger: chart.timeframe)
  }

  /// The minutes shown on the first chip: the chart's while it counts minutes, else the last.
  private var shownMinutes: Timeframe {
    chart.period?.isMinutes == true ? chart.timeframe : chart.minutes
  }

  /// "1m ▾", which opens the minutes per candle, then the longer periods.
  @ViewBuilder private var periodChips: some View {
    Button { showsMinutes = true } label: {
      HStack(spacing: Tokens.Space.xxs) {
        Text(ChartFormat.title(shownMinutes))
        Image(systemName: Self.menuSymbol)
          .imageScale(.small)
      }
    }
    .buttonStyle(.chip(selected: chart.period?.isMinutes == true))
    .accessibilityLabel(Text(ChartText.minutesPerCandle))
    .accessibilityValue(Text(ChartFormat.title(shownMinutes)))
    .choicePanel(isPresented: $showsMinutes) { popover in
      ChoicePanel(title: ChartText.minutesPerCandle, popover: popover) { showsMinutes = false } content: {
        ChipFlow(spacing: Tokens.Space.s) {
          ForEach(ChartPeriod.minuteChoices) { timeframe in
            Button {
              showsMinutes = false
              chart.choose(period: .minutes(timeframe))
            } label: {
              Text(ChartFormat.title(timeframe))
            }
            .buttonStyle(.chip(selected: chart.period == .minutes(timeframe)))
          }
        }
      }
    }
    ForEach(ChartPeriod.longer, id: \.self) { period in
      Button { chart.choose(period: period) } label: {
        Text(Self.title(period))
      }
      .buttonStyle(.chip(selected: chart.period == period))
    }
  }

  /// The chart type (its drawing) and the chart tools, each tinted while its panel is open.
  private var roundButtons: some View {
    HStack(spacing: Tokens.Space.s) {
      Button { showsKinds = true } label: {
        HeaderIcon(lines.kind.glyph, tint: showsKinds ? Palette.info : nil)
      }
      .accessibilityLabel(Text(ChartKindWords.title))
      .accessibilityValue(Text(lines.kind.title))
      .chartKindSheet(isPresented: $showsKinds, selection: $lines.kind)
      Button { showsTools = true } label: {
        HeaderIcon(symbol: Self.toolsSymbol, tint: showsTools ? Palette.info : nil)
      }
      .accessibilityLabel(Text(ChartText.tools))
      .choicePanel(isPresented: $showsTools) { popover in
        ChartToolsPanel(popover: popover, lines: $lines, backToLive: backToLive) { showsTools = false }
      }
    }
    .foregroundStyle(Palette.textPrimary)
    .buttonStyle(.glyph)
    .fixedSize()
  }

  /// Back to the newest candle at the opening zoom, on today's chart once its candles are in.
  private var backToLive: (@MainActor () -> Void)? {
    guard chart.isToday, let series else { return nil }
    return {
      showsTools = false
      withAnimation(Tokens.Motion.quick) { viewport.backToLive(series) }
    }
  }

  static func title(_ period: ChartPeriod) -> LocalizedStringResource {
    switch period {
    case .minutes(let timeframe): ChartFormat.title(timeframe)
    case .day: ChartText.periodDay
    case .week: ChartText.periodWeek
    case .month: ChartText.periodMonth
    case .quarter: ChartText.periodQuarter
    }
  }

  /// Symbols of the minutes chip's chevron and of the tools button.
  static let menuSymbol = "chevron.down"
  static let toolsSymbol = "slider.horizontal.3"
}

/// The chart tools (the design's sheet "Chart tools"): Indicators, which opens the indicators in
/// place, then switches for the order lines, the high and low marks and the volume, then Back to
/// live on today's chart.
private struct ChartToolsPanel: View {
  let popover: Bool
  @Binding var lines: CandleChart.Lines
  let backToLive: (@MainActor () -> Void)?
  let close: @MainActor () -> Void
  @State private var showsIndicators = false

  var body: some View {
    if showsIndicators {
      ChoicePanel(title: ChartText.indicators, popover: popover, close: close, back: (label: ChartText.toolsBack, action: {
        withAnimation(Tokens.Motion.quick) { showsIndicators = false }
      })) {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          group(ChartText.panes) {
            SwitchRow(ChartText.macdToggle, isOn: $lines.macd)
            SwitchRow(ChartText.stochasticToggle, isOn: $lines.stochastic)
            SwitchRow(ChartText.rsiToggle, isOn: $lines.rsi)
            SwitchRow(ChartText.atr(Indicators.atrPeriod), isOn: $lines.atr)
            SwitchRow(ChartText.obvToggle, isOn: $lines.obv)
          }
          group(ChartText.overlays) {
            SwitchRow(ChartText.vwap, isOn: $lines.vwap)
            SwitchRow(ChartText.ema(Indicators.fastEMAPeriod), isOn: $lines.fastEMA)
            SwitchRow(ChartText.ema(Indicators.slowEMAPeriod), isOn: $lines.slowEMA)
            SwitchRow(ChartText.movingAverages, isOn: $lines.movingAverages)
            SwitchRow(ChartText.bollinger, isOn: $lines.bollinger)
          }
        }
      }
    } else {
      ChoicePanel(title: ChartText.tools, popover: popover, close: close) {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          ActionRow(ChartText.indicators, detail: ChartText.indicatorsOn(indicatorsOn), symbol: Symbols.next) {
            withAnimation(Tokens.Motion.quick) { showsIndicators = true }
          }
          SwitchRow(ChartText.orderLines, detail: ChartText.orderLinesDetail, isOn: $lines.orderLines)
          SwitchRow(ChartText.highLow, detail: ChartText.highLowDetail, isOn: $lines.extremes)
          SwitchRow(ChartText.volume, detail: ChartText.volumeDetail, isOn: $lines.volume)
          if let backToLive {
            ActionRow(ChartText.backToLive, detail: ChartText.backToLiveDetail, symbol: Self.liveSymbol,
              action: backToLive)
          }
        }
      }
    }
  }

  /// Indicators drawn now, on the price and in panes.
  private var indicatorsOn: Int {
    [lines.macd, lines.stochastic, lines.rsi, lines.atr, lines.obv, lines.vwap, lines.fastEMA, lines.slowEMA,
      lines.movingAverages, lines.bollinger].filter { $0 }.count
  }

  /// A group's heading ("Under the chart", "On the price"), then its rows.
  private func group(_ title: LocalizedStringResource, @ViewBuilder rows: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Text(title)
        .font(Tokens.Typography.label)
        .textCase(.uppercase)
        .foregroundStyle(Palette.textQuaternary)
        .accessibilityAddTraits(.isHeader)
      rows()
    }
  }

  /// Symbol of Back to live.
  static let liveSymbol = "arrow.counterclockwise"
}

/// The chosen symbol's trades of the day, in words as on the board (mockup IOSChart): the open
/// position first ("Bought 10 @ 12.34 · stop 11.90 · Verified", open), then each closed trade
/// ("Bought 15 @ 8.71 → sold 8.95", its result). The header leads to Activity, on the same day.
private struct DayTrades: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dynamicTypeSize) private var typeSize
  let symbol: String?
  let trades: [DayTrade]
  let position: Position?

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      CardTitleRow(symbol.map(ChartText.tradesIn) ?? ChartText.trades) {
        HeaderLink(ChartText.activity) { app.selectedTab = .activity }
      }
      if trades.isEmpty && position == nil {
        Text(ChartText.noTrades)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textTertiary)
      }
      if let position { openRow(position) }
      // The latest trades, then "Show all N ›": a busy symbol trades many times a day.
      CappedList(trades.sorted { $0.closedAt.date > $1.closedAt.date }, id: \.id, title: ChartText.trades,
        limit: Tokens.Lists.comparedRows) { _, trade in closedRow(trade) }
    }
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard()
  }

  /// The open position: when it filled, what was bought and its stop in the stop's state colour.
  private func openRow(_ position: Position) -> some View {
    let state = position.stop.state
    var line = AttributedString(String(localized: ChartText.bought(position.quantity.text,
      Money.price(position.entryPrice.value))))
    line.swiftUI.foregroundColor = Palette.textSecondary
    var stop = AttributedString(Format.separator + String(localized: L10n.Activity.stopDetail(
      position.stop.price.map { Money.price($0.value) } ?? Format.missing, Board.stopStateTitle(state))))
    stop.swiftUI.foregroundColor = state.tone.text
    return row(time: (position.entry.filledAt ?? position.openedAt).date, what: line + stop) {
      Text(ChartText.openResult)
        .foregroundStyle(Tone.openPosition.text)
    }
  }

  /// A closed trade: when it opened, what was bought and sold, its result in dollars.
  private func closedRow(_ trade: DayTrade) -> some View {
    var line = AttributedString(String(localized: ChartText.boughtSold(trade.quantity.text,
      Money.price(trade.entryPrice.value), Money.price(trade.exitPrice.value))))
    line.swiftUI.foregroundColor = Palette.textSecondary
    return row(time: trade.openedAt.date, what: line) {
      Text(verbatim: Money.signedUSD(trade.resultUsd.value))
        .foregroundStyle(Palette.result(trade.resultUsd.value))
    }
  }

  /// One line of the list: the time, the words (wrapping, never cut) and the result at the end.
  /// From XXL the words take the whole width and the time and result stand under them: beside
  /// those two columns the words broke inside (Spanish Compra).
  @ViewBuilder
  private func row<Result: View>(time: Date, what: AttributedString, @ViewBuilder result: () -> Result) -> some View {
    if typeSize.stacksRows {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        words(what)
        // The time and the result on one line while both fit whole, else the result under
        // the time: beside it, an amount at AX5 broke inside its number.
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
            clock(time)
            Spacer(minLength: Tokens.Space.s)
            figure(result)
          }
          VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            clock(time)
            figure(result)
          }
        }
      }
      .accessibilityElement(children: .combine)
    } else {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        clock(time)
        words(what)
        Spacer(minLength: Tokens.Space.s)
        figure(result)
      }
      .accessibilityElement(children: .combine)
    }
  }

  private func clock(_ time: Date) -> some View {
    Text(time, format: ChartFormat.time)
      .font(Tokens.Typography.captionMono)
      .foregroundStyle(Palette.textTertiary)
      .fixedSize()
  }

  private func words(_ what: AttributedString) -> some View {
    Text(what)
      .font(Tokens.Typography.callout)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// The result, whole: an amount never breaks inside its number.
  private func figure<Result: View>(_ result: () -> Result) -> some View {
    result()
      .font(Tokens.Typography.bodyMono.bold())
      .fixedSize()
  }
}

/// The Chart tab while its bars load (see `ChartTab.loadingView`): the chart's own card in the
/// chart's own sizes (`CandleChart`): the readout's line with the caption, the legend's line when
/// the chart draws one, the price pane and every enabled study pane, so the chart takes its place
/// without a jump.
private struct LoadingChart: View {
  let caption: LocalizedStringResource
  let lines: CandleChart.Lines
  /// The chosen interval, which the legend's lines depend on.
  let timeframe: Timeframe
  /// Height of the price pane, the chart's own (`CandleChart.plotHeight`).
  var plotHeight = CandleChart.priceHeight

  /// The silhouette's candles and the price pane's grid lines across and down, as the board's.
  static let candles = 34
  static let rows = 5
  static let columns = 4

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      // The readout's line: "Loading ABCD · 1 min bars" over the chart's own readout with sample
      // figures, laid out but not drawn, so the line is as tall as the readout it gives way to
      // (two lines at the largest text sizes, as the readout wraps there).
      ZStack(alignment: .topLeading) {
        CandleChart.readoutRow(.sample, shapes: ReadoutShapes([]))
          .hidden()
        Text(caption)
          .foregroundStyle(Palette.textQuaternary)
          .fixedSize()
      }
      .font(Tokens.Typography.captionMono)
      .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
      // The legend's names in their own row, values to come, as skeleton of their own size.
      CandleChart.legend(CandleChart.priceLegend(lines, intraday: timeframe.isIntraday))
        .skeleton(true)
      Skeleton(nil) {
        VStack(spacing: 0) {
          SkeletonCandles(candles: Self.candles, rows: Self.rows, columns: Self.columns,
            axisWidth: CandleChart.axisLabelWidth, showsTime: true, volume: lines.volume, builds: true)
            .frame(height: plotHeight)
          ForEach(lines.panes, id: \.self) { _ in
            SkeletonPane(axisWidth: CandleChart.axisLabelWidth)
              .frame(height: CandleChart.paneHeight)
              .overlay(alignment: .top) { SkeletonGridLine() }
          }
        }
      }
    }
    .padding(Tokens.Space.l)
    .tickrCard()
    .dynamicTypeSize(...CandleChart.largestText)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(caption))
    .accessibilityAddTraits(.updatesFrequently)
  }
}

/// The landscape chart's price pane fitted to the screen (mockup page p-landchart, variant A): the
/// symbols and the chart card fill the height between the top bar and the tab bar.
enum LandscapeFit {
  /// The price pane's height that ends the chart card `reserve` points above the bottom of
  /// `visible` (the scroll view's height between its bars), given the card's and the symbols'
  /// `chrome` around the pane; never under `minimum` (the card then scrolls).
  static func plot(visible: CGFloat, chrome: CGFloat, reserve: CGFloat, minimum: CGFloat) -> CGFloat {
    max(minimum, visible - reserve - chrome)
  }
}
