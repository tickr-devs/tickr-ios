import SwiftUI
import TickrDesign
import TickrKit
import TickrScreens

/// The Chart tab: one symbol's candles on one recorded day, with the bot's indicator lines, its
/// entry, exit and stop, and the day's trades: the day picked on Home (board PHomeHeader). Pick the
/// symbol with the chips, the period under the chart (above it at an accessibility text size);
/// touch and hold the chart for a candle.
/// An iPhone turned to landscape shows the chart on the whole screen: one line with the symbol and
/// its figures on top, the chart fitted to the height, the period row under it and a side column
/// (quote, position, the day's trades) that folds away; no tab bar. Turning back, or the ×, returns
/// to the screen above. The button on the chart turns the screen itself, for a phone whose
/// rotation is locked.
struct ChartTab: View {

  @Environment(AppModel.self) private var app
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.windowButtons) private var windowButtons
  @State private var chart = Container.shared.chartModel()
  @State private var places = Container.shared.openPlaces()
  @State private var lines = CandleChart.Lines(kept: .standard)
  @State private var viewport = ChartViewport()
  /// The screen starts at the display's edge: no status bar above it (the folded Duo's clock
  /// stands at the side).
  @State private var startsAtEdge = false
  /// The side column of the whole-screen chart is open; nil until the person chooses, and then
  /// the screen's length decides (`FullChartFit.opensSide`).
  @AppStorage(ChartKeys.fullSide) private var sideChoice: Bool?
  /// The screen now is long enough for the side column to open by itself (`FullChartFit.opensSide`).
  @State private var sideFits = false

  /// The second of two charts is the one the period row and the chart type act on.
  @State private var secondActive = false
  @State private var secondViewport = ChartViewport()
  @State private var secondKind = ChartKind.candles
  @State private var choosesSecond = false
  /// Height of each of two charts one over the other, grown with their labels' text.
  @ScaledMetric(relativeTo: .caption2) private var stackedHeight = Tokens.TwoCharts.stacked

  /// An iPhone in landscape.
  private var compactHeight: Bool { verticalSizeClass == .compact }

  /// The chart fills the screen: an iPhone in landscape with a chart to show.
  private var full: Bool { compactHeight && showsBoard && app.connection.url != nil }

  private var headerScrolls: Bool {
    Self.headerScrolls(at: typeSize, full: full, showsBoard: showsBoard, connected: app.connection.url != nil)
  }

  private var hasDayBar: Bool {
    Self.hasDayBar(at: typeSize, full: full, showsBoard: showsBoard, connected: app.connection.url != nil)
  }

  /// The whole-screen chart's side column is open.
  private var sideOpen: Bool { sideChoice ?? sideFits }

  var body: some View {
    // On the whole screen the content takes exactly the height between the bars. It is read here and
    // not from the scroll view, which gives its new height an update late: a turn then drew the
    // chart three times.
    GeometryReader { room in
      ScrollView {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          // On the whole screen the top line says it (`FullChartTopLine`).
          if !full {
            ConnectionPrompt()
            BotDownPill()
          }
          if headerScrolls {
            // Content of the page here, so on the cards' surface.
            dayBar
              .frame(maxWidth: .infinity, alignment: .leading)
              .tickrCard()
          }
          if let url = app.connection.url {
            content(url)
          }
        }
        // The design's gap between the top bar and the symbol chips: without it the chips sat
        // right under the bar's glass. On the whole screen the chart takes every point.
        .padding(.top, full ? .zero : Tokens.Space.m)
        // A page without a bar starts under an iPad window's buttons, at its whole width.
        .padding(.top, full || hasDayBar ? .zero : windowButtons.height)
        .padding(.horizontal, full ? Tokens.Space.s : Tokens.Space.l)
        .padding(.bottom, full ? .zero : Tokens.Space.xl)
        .frame(height: full ? room.size.height : nil, alignment: .top)
      }
      // The whole-screen chart is fitted to the height, so nothing moves under a drag.
      .scrollBounceBehavior(full ? .basedOnSize : .automatic)
      .scrollEdgeHints()
      .scrollContentBackground(.hidden)
    }
    .safeAreaInset(edge: .trailing, spacing: .zero) {
      // Two charts take the whole width.
      if full, chart.second == nil {
        FullChartSide(quote: chart.quote, holding: chart.holding,
          trades: chart.day == nil ? nil : chart.trades,
          today: chart.day == nil || chart.isToday, replayed: chart.replay.player?.minute, open: sideOpen) {
          sideChoice = !sideOpen
        }
          .dynamicTypeSize(...CandleChart.largestText)
      }
    }
    .background {
      // The whole-screen chart stands on the surface its card has in portrait.
      TickrBackground()
        .overlay {
          // At once, as the bars on it: faded in, it would show them on two backgrounds in the turn.
          // Larger than the screen: the whole tab slides up from the upright screen's top meanwhile.
          if full { Palette.surface.padding(-FullChartFit.turnSlide).ignoresSafeArea().transition(.identity) }
        }
    }
    // The screen starts with the symbol: no system bar, so the day bar sits right under the
    // status bar (the tab's name stays for VoiceOver). The chart follows the day live, and a
    // vertical pull would compete with the chart's own drags, so there is no pull-to-refresh.
    .tabRoot(.chart, barHidden: full)
    .onChange(of: lines) { _, chosen in chosen.keep(in: .standard) }
    .toolbarVisibility(.hidden, for: .navigationBar)
    // The symbol and the day stay on top as the screen's own bar, right under the status bar
    // (at an accessibility text size they scroll with the page: `headerScrolls`).
    .safeAreaBar(edge: .top) {
      if full {
        FullChartTopLine(chart: chart, url: app.connection.url) { Self.turn(to: .portrait) }
          .dynamicTypeSize(...CandleChart.largestText)
      } else if hasDayBar {
        dayBar
          // On Liquid Glass, as the system's own bars: the chart scrolling under it never shows
          // through the symbol and its price.
          .glassEffect(.regular, in: .rect(cornerRadius: Tokens.Radius.large))
          // In an iPad window (Stage Manager, a narrow window shows this layout) the window
          // controls sit in the top leading corner: the bar moves past them and narrows to fit.
          // On iPhone there are no controls and nothing moves.
          .containerCornerOffset(.leading, sizeToFit: true)
          .padding(.horizontal, Tokens.Space.s)
          // Under a status bar the bar follows it; at the display's edge it keeps a gap.
          .padding(.top, startsAtEdge ? Tokens.Space.s : 0)
      }
    }
    .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.top <= 0 } action: { startsAtEdge = $0 }
    // The period row, the chart type and the tools under the whole-screen chart.
    .safeAreaInset(edge: .bottom, spacing: .zero) {
      if full {
        controls
          .dynamicTypeSize(...CandleChart.largestText)
          .padding(.horizontal, Tokens.Space.s)
          // The chart comes to its place from below while the phone turns: under the row, not over it.
          .background(Palette.surface)
          .overlay(alignment: .top) { FullChartRule() }
      }
    }
    // By the long side, the same whichever way the phone is held; read again when a Duo folds.
    .onGeometryChange(for: Bool.self) {
      FullChartFit.opensSide(screenLength: max($0.size.width, $0.size.height))
    } action: { sideFits = $0 }
    .task(id: app.connection.url) {
      guard let url = app.connection.url else { return }
      await chart.load(url, preferring: app.selectedSymbol ?? app.status?.positions.first?.symbol)
    }
    // The symbol shown is the app's selected one, so the iPad and the unfolded Duo's Mac screens
    // open on it after a resize or a fold (`AdaptiveRoot`).
    .onChange(of: chart.symbol) { _, symbol in
      if let symbol, app.selectedSymbol != symbol { app.selectedSymbol = symbol }
    }
    // So does the period, both ways (`OpenPlaces`).
    .onAppear {
      if let period = places.chartOpens(with: chart.period) { chart.choose(period: period) }
    }
    .onChange(of: chart.period) { _, period in places.chartShows(period) }
    // The app's one shown day: another tab's pick shows here.
    .task(id: app.shownDay) {
      guard let url = app.connection.url else { return }
      await chart.follow(url)
    }
    // Back from a cut: what was chosen or failed while the link was down is read at once.
    .onChange(of: app.connectionState.failure == nil) { _, up in
      guard up, let url = app.connection.url else { return }
      Task {
        await chart.recover(url)
        await chart.second?.recover(url)
      }
    }
    // Only while the chart is on screen: a hidden one stands still.
    .task(id: chart.replay.pace) { await chart.replay.run() }
    .modifier(ChartFeeds(chart: chart, viewport: viewport))
    .task(id: compared) {
      guard let url = app.connection.url else { return }
      await chart.comparison.follow(compared, from: Container.shared.apiClient(app.connection.endpoint(for: url)))
    }
    // Another chart of the day beside it, read by itself.
    .task(id: SecondKey(open: chart.second != nil, day: chart.selectedDay, phase: chart.phase, url: app.connection.url)) {
      await chart.second?.stand(beside: chart, from: app.connection.url)
    }
    // One tool at a time.
    .onChange(of: chart.comparison.isOpen) { _, compares in
      if compares { chart.closeSecond() }
    }
    .onChange(of: chart.second == nil) {
      secondActive = false
      secondViewport = ChartViewport()
    }
  }

  /// The symbol, its price and the day.
  private var dayBar: some View {
    DayBar(chart: chart, url: app.connection.url)
      .padding(.horizontal, Tokens.Space.m)
      .padding(.vertical, Tokens.Space.s)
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
        ReadFailureNote(ChartText.failedTitle, detail: cause, standsAlone: true)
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
  /// (above it at an accessibility text size), then why the bot acted and the day's trades. On the
  /// whole screen only the chart is left of them, in the same place of the same column, so turning
  /// the phone keeps the chart and what it remembers, its zoom included.
  private func board(_ url: URL) -> some View {
    // What leaves the whole screen folds instead of going: turning back finds it built, and the
    // turn does not wait for it.
    VStack(alignment: .leading, spacing: full ? .zero : Tokens.Space.m) {
      SymbolChips(chart: chart, url: url, loading: chart.day == nil && showsBoard, offScreen: full)
        .folded(full)
      // At the largest text sizes the controls' rows grow tall and the chart fills the screen:
      // above the chart they stay on the first screen instead of under the tab bar.
      if typeSize.isAccessibilitySize {
        controls
          .folded(full)
      }
      // While the link is down the chart and the day's cards dim as every other screen's figures;
      // the symbols and the controls stay as they are, still usable (as Activity's pane picker).
      charts
        .linkDownDimmed()
      // The controls stay live while the bars load, as on the Mac: another period
      // never takes them away and back.
      if !typeSize.isAccessibilitySize {
        controls
          .folded(full)
      }
      VStack(alignment: .leading, spacing: Tokens.Space.m) { dayCards }
        .linkDownDimmed()
        .folded(full)
    }
  }

  /// The period row, the chart type and the tools; with two charts the first two act on the active one.
  private var controls: some View {
    ChartControls(chart: chart, active: secondActive ? chart.second ?? chart : chart, url: app.connection.url,
      lines: secondActive ? secondLines : $lines, viewport: secondActive ? $secondViewport : $viewport)
  }

  /// The chart, and while two are open the second one: under it on an upright phone, beside it on the
  /// whole screen. The first keeps its place in the layout, so it is not built again.
  private var charts: some View {
    let layout = full ? AnyLayout(HStackLayout(spacing: .zero)) : AnyLayout(VStackLayout(spacing: .zero))
    let two = chart.second != nil, boxed = two && !full
    return layout {
      half(chart, .first, lines: two ? withoutPanes($lines) : $lines, viewport: $viewport)
      if let second = chart.second {
        FullChartRule(vertical: full)
        half(second, .second, lines: withoutPanes(secondLines), viewport: $secondViewport)
          .modifier(ChartFeeds(chart: second, viewport: secondViewport))
      }
    }
    .clipShape(.rect(cornerRadius: boxed ? Tokens.Radius.card : .zero))
    .tickrCard(tint: boxed ? nil : .clear, fill: boxed ? Palette.surface : .clear)
    .tourTarget(.chart)
  }

  /// One chart, with a line over it that names it while there are two.
  private func half(
    _ shown: ChartModel, _ half: ChartSync.Half, lines: Binding<CandleChart.Lines>, viewport: Binding<ChartViewport>
  ) -> some View {
    let two = chart.second != nil, isSecond = half == .second
    return VStack(spacing: .zero) {
      if two {
        ChartHalfHeader(symbol: shown.symbol, period: shown.period.map(ChartControls.title), active: secondActive == isSecond,
          second: isSecond ? secondHeader(shown) : nil) { secondActive = isSecond }
          .dynamicTypeSize(...CandleChart.largestText)
      }
      ChartSlot(chart: shown, lines: lines, viewport: viewport, framed: !full && !two, expand: two ? nil : expand,
        link: two ? chart.link : nil, half: half)
        .padding(.horizontal, two ? Tokens.Space.s : .zero)
        .frame(height: two && !full ? stackedHeight : nil)
    }
    .simultaneousGesture(TapGesture().onEnded { secondActive = isSecond }, isEnabled: two)
  }

  private func secondHeader(_ second: ChartModel) -> ChartHalfHeader<FullChartSymbolList>.Second {
    ChartHalfHeader.Second(choosing: $choosesSecond, close: { chart.closeSecond() }, symbols: { popover in
      FullChartSymbolList(symbols: chart.symbols, selected: second.symbol, open: Set(chart.openSymbols), popover: popover,
        pick: { symbol in
          if let url = app.connection.url { Task { await second.show(symbol: symbol, from: url) } }
        }, close: { choosesSecond = false })
    })
  }

  /// The second chart's lines: the first one's, drawn as the second's own type.
  private var secondLines: Binding<CandleChart.Lines> {
    Binding(get: {
      var second = lines
      second.kind = secondKind
      return second
    }, set: { chosen in
      secondKind = chosen.kind
      var first = chosen
      first.kind = lines.kind
      lines = first
    })
  }

  /// `lines` without the study panes: half a screen has no room for them. They stay chosen.
  private func withoutPanes(_ lines: Binding<CandleChart.Lines>) -> Binding<CandleChart.Lines> {
    Binding(get: { lines.wrappedValue.withoutPanes }, set: { _ in })
  }

  /// Why the bot acted on the symbol, then its trades of the day.
  @ViewBuilder
  private var dayCards: some View {
    // The reasons are the whole day's: in a replay they would tell what comes.
    if chart.symbol != nil, !chart.replay.isOpen {
      DecisionsCard(decisions: chart.shownDecisions, failure: chart.shownDecisionsFailure)
    }
    // A replay still being read, or with nothing to play, says nothing about the day's trades.
    if chart.day != nil, !chart.replay.isOpen || chart.replay.phase == .open {
      DayTrades(symbol: chart.symbol, trades: chart.trades, holding: chart.holding, replayed: chart.replay.isOpen)
    }
  }

  /// The button that turns the screen to the whole-screen chart: on an iPhone held upright. An
  /// iPad's window does not turn on its own.
  private var expand: (@MainActor () -> Void)? {
    guard !compactHeight, UIDevice.current.userInterfaceIdiom == .phone else { return nil }
    return { Self.turn(to: .landscapeRight) }
  }

  /// Turns the screen, also while the phone's rotation is locked; the next turn of the phone is
  /// followed again.
  private static func turn(to orientations: UIInterfaceOrientationMask) {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) else { return }
    scene.requestGeometryUpdate(.iOS(interfaceOrientations: orientations))
  }

  /// What the compared symbols' candles are read of; nil while none is compared or no candle is drawn.
  private var compared: ComparisonSession.Reading? {
    guard let url = app.connection.url, chart.drawnSeries != nil else { return nil }
    return chart.comparison.reading(beside: chart.symbol, ComparisonSession.Reading(
      endpoint: app.connection.endpoint(for: url), day: chart.selectedDay, live: chart.isToday,
      interval: chart.timeframe, range: chart.range, first: chart.times.realCandles.first?.start,
      linked: app.connectionState.failure == nil))
  }

  /// Changes whenever the day the second chart shows is read anew.
  private struct SecondKey: Equatable {
    let open: Bool
    let day: WireDate?
    let phase: ChartModel.Phase
    let url: URL?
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
}

/// The screen's top bar as on the design (IOS2Chart): the symbol with its last price and the day's
/// change on one row, "● Live" under it while the day is today, and the day's high, low and volume.
/// The day is picked on Home only (board PHomeHeader). At large text sizes the price goes under the
/// symbol.
private struct DayBar: View {
  @Environment(AppModel.self) private var app
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.readFailureContext) private var readContext
  let chart: ChartModel
  let url: URL?

  var body: some View {
    // One row while it fits; at the largest text sizes the badge takes a line of its own
    // under the symbol and its quote, so the price never breaks inside its number. Where only the
    // change's period is too long for the row ("desde el 1 dic 2025"), it moves beside "● Live" and
    // the day's figures stay.
    ViewThatFits(in: .horizontal) {
      row(periodUnder: false)
      row(periodUnder: true)
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        heading(periodUnder: false)
        badge
      }
    }
  }

  private func row(periodUnder: Bool) -> some View {
    HStack(alignment: .center, spacing: Tokens.Space.s) {
      heading(periodUnder: periodUnder)
      Spacer(minLength: 0)
      if !typeSize.stacksRows, !symbolless { dayStats }
      badge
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
        ChartQuote(chart: chart, figure: Tokens.Typography.figure, saysPeriod: !periodUnder)
      }
      // Never "Live" while the link to the bot is down: the price then stands still, and the
      // header's connection state says why; nor while the bot is stopped, silent or has no status,
      // with or without a position open.
      let saysLive = chart.isToday && readContext?.connectionDown != true && !app.pricesStand
      if chart.replay.isOpen || saysLive || periodUnder {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          if chart.replay.isOpen || saysLive { mark }
          if periodUnder { ChartQuotePeriod(chart: chart) }
        }
      }
    }
  }

  /// "● Live", or in a replay its day, in the same room, so the chart under the bar stays when a replay
  /// opens. At large text sizes, where the replay's words may wrap, they take the height they need and
  /// "● Live" its own: a row kept free for them stood empty under it.
  private var mark: some View {
    ZStack(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
      // It keeps its place while no candle is drawn or the price stands still: nothing on screen is
      // live then, nor in a replay.
      if chart.replay.isOpen || !chart.barsAreLive {
        ChartLiveMark(chart: chart).hidden()
      } else {
        ChartLiveMark(chart: chart)
      }
      if chart.replay.isOpen {
        ChartReplayMark(chart: chart, url: url)
          .frame(height: typeSize.stacksRows ? nil : .zero)
      }
    }
  }

  /// The demo day's badge.
  @ViewBuilder
  private var badge: some View {
    // The screen's own bar stands in for the title row: the demo day's badge ends it, as on
    // every other screen (`ScreenBar`).
    if app.connection.showsDemo {
      EnvironmentBadge.demoDay
    }
  }

  /// The shown candles' high, low and volume, small and dim at the bar's end, as on the design.
  private var dayStats: some View {
    let candles = chart.drawnCandles ?? []
    let loading = chart.drawnCandles == nil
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
    .opacity(chart.nothingToReplay ? 0 : 1)
  }
}

/// The symbols' chips in a row that scrolls sideways and keeps the chosen one in view.
struct SymbolRow<Chip: View>: View {
  let symbols: [String]
  let chosen: String?
  let range: ChartRange
  /// Off the screen while the chart takes the whole of it.
  let offScreen: Bool
  @ViewBuilder let chip: (String) -> Chip
  /// Sent to the row's start, which a new list has before its chips are laid out.
  @State private var position = ScrollPosition()

  var body: some View {
    // The chosen symbol stays in view: when the chart opens, and when the symbol or the range
    // changes (the row was left scrolled to its start, the chosen chip off screen).
    ScrollViewReader { proxy in
      chips
        .onAppear { reveal(proxy, animated: false) }
        .onChange(of: chosen) { reveal(proxy, animated: true) }
        .onChange(of: range) { reveal(proxy, animated: false) }
        .onChange(of: symbols) { reveal(proxy, animated: false) }
        // Turned back from the whole-screen chart the row stands at its start again: revealed once
        // it has its height, and again at the width the turn ends on.
        .onChange(of: offScreen) { if !offScreen { reveal(proxy, animated: false) } }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in reveal(proxy, animated: false) }
    }
  }

  private func reveal(_ proxy: ScrollViewProxy, animated: Bool) {
    guard let chosen else { return }
    withAnimation(animated ? Tokens.Motion.quick : nil) {
      if symbols.contains(chosen) {
        proxy.scrollTo(chosen, anchor: .center)
      } else {
        // A replayed day can lack the symbol: its shorter row would keep the place of the row before.
        position.scrollTo(edge: .leading)
      }
    }
  }

  private var chips: some View {
    // A day lists well over a thousand symbols with bars: only the chips in view are built (lazy).
    ScrollView(.horizontal) {
      LazyHStack(spacing: Tokens.Space.s) {
        ForEach(symbols, id: \.self) { chip($0) }
      }
    }
    .scrollPosition($position)
    .withoutScrollIndicators()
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
  /// Off the screen while the chart takes the whole of it.
  var offScreen = false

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

  /// The open position on `symbol` as the status reports it: its quantity and its stop.
  private func positionEvent(_ symbol: String) -> AnyHashable? {
    guard let position = app.status?.positions.first(where: { $0.symbol == symbol }) else { return nil }
    return AnyHashable([AnyHashable(position.quantity.text), AnyHashable(position.stop.state),
      AnyHashable(position.stop.price)])
  }

  private var chipRow: some View {
    // The open and traded sets are made once per update, not searched per chip.
    let open = Set(chart.openSymbols)
    let traded = Set(chart.listedDay?.trades.map(\.symbol) ?? [])
    return SymbolRow(symbols: chart.symbols, chosen: chart.symbol, range: chart.range, offScreen: offScreen) { symbol in
      chip(symbol, open: open.contains(symbol), traded: traded.contains(symbol))
    }
    .sensoryFeedback(.selection, trigger: chart.symbol)
  }

  private func chip(_ symbol: String, open: Bool, traded: Bool) -> some View {
    let selected = symbol == chart.symbol
    return Button {
      Task { await chart.show(symbol: symbol, from: url) }
    } label: {
      // As on the design, one dot after the symbol: teal for an open position (pulsing only
      // while the status saying so is current), the chip's ink for a symbol the bot traded.
      HStack(spacing: Tokens.Space.xs) {
        SymbolText(symbol)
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
/// While a day is replayed or the drawing tool is open, that tool's controls stand in the row's place,
/// at the row's height.
private struct ChartControls: View {
  /// The screen's chart, which the tools work on.
  let chart: ChartModel
  /// The one whose period, type and window are shown: the second of two charts while it is active.
  let active: ChartModel
  let url: URL?
  @Binding var lines: CandleChart.Lines
  @Binding var viewport: ChartViewport
  /// The minutes per candle, the chart-type choice and the chart tools are open.
  @State private var showsMinutes = false
  @State private var showsKinds = false
  @State private var showsTools = false

  var body: some View {
    ZStack {
      // Kept under a tool's controls: the row keeps its height, and the tools' sheet that opened
      // the tool closes from where it stands.
      let tool = chart.replay.isOpen || chart.drawings.isOpen
      periodRow
        .opacity(tool ? 0 : 1)
        .allowsHitTesting(!tool)
        .accessibilityHidden(tool)
      if chart.replay.isOpen {
        replayBar
      } else if chart.drawings.isOpen {
        @Bindable var drawings = chart.drawings
        DrawingBar(board: $drawings.board, wide: false) { drawings.close() }
      }
    }
  }

  @ViewBuilder private var replayBar: some View {
    let session = chart.replay
    let done: @MainActor () -> Void = { Task { await chart.endReplay(url) } }
    if let player = session.player {
      ReplayBar(player: Binding(get: { session.player ?? player }, set: { session.player = $0 }), wide: false, done: done)
    } else {
      ReplayWaitingBar(done: done)
    }
  }

  private var periodRow: some View {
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
    .sensoryFeedback(.selection, trigger: active.timeframe)
  }

  /// The minutes shown on the first chip: the chart's while it counts minutes, else the last.
  private var shownMinutes: Timeframe {
    active.period?.isMinutes == true ? active.timeframe : active.minutes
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
    .buttonStyle(.chip(selected: active.period?.isMinutes == true))
    .accessibilityLabel(Text(ChartText.minutesPerCandle))
    .accessibilityValue(Text(ChartFormat.title(shownMinutes)))
    .choicePanel(isPresented: $showsMinutes) { popover in
      ChoicePanel(title: ChartText.minutesPerCandle, popover: popover) { showsMinutes = false } content: {
        ChipFlow(spacing: Tokens.Space.s) {
          ForEach(ChartPeriod.minuteChoices) { timeframe in
            Button {
              showsMinutes = false
              active.choose(period: .minutes(timeframe))
            } label: {
              Text(ChartFormat.title(timeframe))
            }
            .buttonStyle(.chip(selected: active.period == .minutes(timeframe)))
          }
        }
      }
    }
    ForEach(ChartPeriod.longer, id: \.self) { period in
      Button { active.choose(period: period) } label: {
        Text(Self.title(period))
      }
      .buttonStyle(.chip(selected: active.period == period))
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
        ChartToolsPanel(popover: popover, lines: $lines, chart: chart, draw: openDrawing,
          two: turnTwo, replay: openReplay, backToLive: backToLive) { showsTools = false }
      }
    }
    .foregroundStyle(Palette.textPrimary)
    .buttonStyle(.glyph)
    .fixedSize()
  }

  /// Opens the drawing tool; nil while there are no candles to draw on or the symbol's
  /// drawings cannot be read.
  private var openDrawing: (@MainActor () -> Void)? {
    guard chart.drawnSeries != nil, chart.drawings.unreadable == nil else { return nil }
    return {
      showsTools = false
      // One tool at a time.
      chart.comparison.close()
      chart.closeSecond()
      chart.drawings.open()
    }
  }

  /// Opens the second chart, or closes it; nil while the first has no symbol.
  private var turnTwo: (@MainActor () -> Void)? {
    guard chart.symbol != nil else { return nil }
    return {
      showsTools = false
      withAnimation(Tokens.Motion.standard) {
        if chart.second == nil { chart.openSecond() } else { chart.closeSecond() }
      }
    }
  }

  /// Opens the replay; nil while no finished day is recorded.
  private var openReplay: (@MainActor () -> Void)? {
    guard let url, chart.symbol != nil, !chart.replayDays.isEmpty else { return nil }
    return {
      showsTools = false
      Task { await chart.startReplay(url) }
    }
  }

  /// Back to the newest candle at the opening zoom, on today's chart once its candles are in.
  private var backToLive: (@MainActor () -> Void)? {
    guard active.isToday, let series = active.drawnSeries else { return nil }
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

/// The chart tools (the design's sheet "Chart tools"): the tools that take the period row's place
/// (drawing, the replay of a day), the second chart, and the comparison of symbols, which opens in place
/// as Indicators under them, then switches for the order lines, the high and low marks and the volume, then Back
/// to live on today's chart.
private struct ChartToolsPanel: View {
  let popover: Bool
  @Binding var lines: CandleChart.Lines
  /// Its symbols and the ones compared.
  let chart: ChartModel
  /// Opens the drawing tool; nil leaves its cell out, as there are no candles to draw on.
  let draw: (@MainActor () -> Void)?
  /// Opens or closes the second chart; nil leaves its cell out.
  let two: (@MainActor () -> Void)?
  /// Opens the replay; nil leaves its cell out, as there is no day to replay.
  let replay: (@MainActor () -> Void)?
  let backToLive: (@MainActor () -> Void)?
  let close: @MainActor () -> Void
  @State private var showsIndicators = false
  @State private var showsComparison = false
  @Environment(\.dynamicTypeSize) private var typeSize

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
    } else if showsComparison {
      ComparisonPanel(session: chart.comparison, symbols: chart.symbols, shown: chart.symbol, popover: popover,
        close: close, back: (label: ChartText.toolsBack, action: {
          withAnimation(Tokens.Motion.quick) { showsComparison = false }
        }))
    } else {
      ChoicePanel(title: ChartText.tools, popover: popover, close: close) {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          cells {
            if let draw {
              ChoiceCell(DrawingWords.title, action: draw) {
                ChoiceSymbol(Image(systemName: DrawingSymbols.open))
              }
              .accessibilityIdentifier(DrawingBar.openID)
            }
            ChoiceCell(ComparisonWords.title, chosen: chart.comparison.isOpen, action: compare) {
              ChoiceSymbol(Image(systemName: ComparisonLook.symbol))
            }
            .accessibilityIdentifier(ComparisonPanel.openID)
            if let two {
              ChoiceCell(TwoChartsWords.title, chosen: chart.second != nil, action: two) {
                ChoiceSymbol(TwoChartsSymbols.open)
              }
              .accessibilityIdentifier(TwoChartsID.open)
            }
            if let replay {
              ChoiceCell(ReplayWords.title, action: replay) {
                ChoiceSymbol(Image(systemName: ReplaySymbols.open))
              }
              .accessibilityIdentifier(ReplayID.open)
            }
          }
          DrawingsUnreadable(chart.drawings)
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

  private func compare() {
    withAnimation(Tokens.Motion.quick) { showsComparison = true }
  }

  /// The tools side by side, or one under another at accessibility text sizes.
  private func cells(@ViewBuilder _ tools: () -> some View) -> some View {
    let layout = typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: Tokens.Space.s))
      : AnyLayout(HStackLayout(spacing: Tokens.Space.s))
    return layout { tools() }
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
  let holding: ChartHolding?
  /// The day is being replayed: Activity shows another moment, so nothing leads there.
  let replayed: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      CardTitleRow(symbol.map(ChartText.tradesIn) ?? ChartText.trades) {
        if !replayed { HeaderLink(ChartText.activity) { app.selectedTab = .activity } }
      }
      if trades.isEmpty && holding == nil {
        Text(replayed ? ReplayWords.noTradesYet : ChartText.noTrades)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textTertiary)
      }
      if let holding { openRow(holding) }
      // The latest trades, then "Show all N ›": a busy symbol trades many times a day.
      CappedList(trades.sorted { $0.closedAt.date > $1.closedAt.date }, id: \.id, title: ChartText.trades,
        limit: Tokens.Lists.comparedRows) { _, trade in closedRow(trade) }
    }
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard()
  }

  /// The open position: when it filled, what was bought and its stop in the stop's state colour.
  private func openRow(_ holding: ChartHolding) -> some View {
    var line = AttributedString(String(localized: ChartText.bought(holding.quantity.grouped,
      Money.price(holding.entryPrice.value))))
    line.swiftUI.foregroundColor = Palette.textSecondary
    let price = holding.stop.map { Money.price($0) } ?? Format.missing
    let words = holding.coverTitle.map { L10n.Activity.stopDetail(price, $0) }
      ?? ReplayWords.stopAt(price)
    var stop = AttributedString(Format.separator + String(localized: words))
    stop.swiftUI.foregroundColor = holding.coverState?.tone.text ?? Palette.textSecondary
    return row(time: holding.boughtAt, what: line + stop) {
      if let result = holding.result {
        Text(verbatim: Money.signedUSD(result))
          .foregroundStyle(Palette.result(result))
      } else {
        Text(ChartText.openResult)
          .foregroundStyle(Tone.openPosition.text)
      }
    }
  }

  /// A closed trade: when it opened, what was bought and sold, its result in dollars.
  private func closedRow(_ trade: DayTrade) -> some View {
    var line = AttributedString(String(localized: ChartText.boughtSold(trade.quantity.grouped,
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
    Text(verbatim: ClockText.minutes(time))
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

extension ChartTab {
  /// Whether the symbol and the day scroll away with the page. At an accessibility text size they
  /// stand five lines tall: kept on top they took about 40 % of an iPhone's screen from the chart.
  static func headerScrolls(at size: DynamicTypeSize, full: Bool, showsBoard: Bool, connected: Bool) -> Bool {
    size.isAccessibilitySize && !full && showsBoard && connected
  }

  /// Whether the symbol and the day stand on top as the screen's own bar. Without it (and off the
  /// whole screen) the page starts at the top itself.
  static func hasDayBar(at size: DynamicTypeSize, full: Bool, showsBoard: Bool, connected: Bool) -> Bool {
    !size.isAccessibilitySize && !full && showsBoard && connected
  }
}
