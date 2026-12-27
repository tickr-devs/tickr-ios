import SwiftUI
import TickrDesign
import TickrKit

/// One symbol's chart on the Chart tab, or what stands in its place while its candles are read or
/// cannot be. Alone it has a card of its own; one of two charts, and the whole-screen chart, fill the
/// height they are given.
struct ChartSlot: View {
  @Environment(AppModel.self) private var app
  let chart: ChartModel
  @Binding var lines: CandleChart.Lines
  @Binding var viewport: ChartViewport
  let framed: Bool
  /// Opens the chart on the whole screen; nil draws no button.
  let expand: (@MainActor () -> Void)?
  /// The crosshair shared by two charts; nil with one.
  let link: ChartSync?
  let half: ChartSync.Half

  /// The chart, or the skeleton standing in the chart's own card, its size.
  var body: some View {
    // Everything drawn with the candles is read here, with them. The slot builds its content in
    // its own update, which the model's next times or studies also start: read in there, they
    // would meet the candles this screen last passed, another day's when the tour swaps the bot's
    // day for the demo day, and the chart would draw one day's candles on another day's axis.
    // The bot's trades, position and strategy marks belong to the chosen day: on a longer range
    // they stay off it. The live bid belongs to today whatever the period, as in the line above.
    let oneDay = chart.range == .oneDay
    let times = chart.times, studies = chart.studies, readoutShapes = chart.readoutShapes, atr = chart.atr
    let trades = oneDay ? chart.trades : [], position = oneDay ? chart.holding : nil
    let events = oneDay ? chart.events : [], livePrice = chart.livePrice
    let replaySlots = chart.replaySlots, pace = chart.replay.pace
    let growsBars = !chart.replay.isOpen || (1...ReplayPlayer.openingSpeed).contains(pace)
    let closesAt = app.pricesStand ? nil : chart.formingClosesAt, botClockOffset = app.botClockOffset
    let comparison = chart.comparison.comparison(chart.symbol, over: times.realCandles, chart.timeframe)
    let shown = app.selectedTab == .chart
    return LoadingSlot(chart.drawnSeries) { series in
      HeldChart(chart: CandleChart(series: series, times: times, studies: studies, readoutShapes: readoutShapes,
        atr: atr, trades: trades, position: position, events: events,
        lines: comparison == nil ? lines : lines.compared,
        livePrice: livePrice, viewport: $viewport, replaySlots: replaySlots, growsBars: growsBars,
        drawings: chart.drawings, comparison: comparison, link: link, half: half,
        closesAt: closesAt, botClockOffset: botClockOffset, framed: framed,
        expand: expand, closePane: { lines.remove($0) }), shown: shown)
        // Its panes have a fixed height: past this size the scale's tags and legends would
        // cover each other and the candles.
        .dynamicTypeSize(...CandleChart.largestText)
    } placeholder: {
      notDrawn
    }
  }

  /// What stands in the chart's place while no candle is drawn: the loading chart while bars are
  /// on their way (after a short grace, so a quick answer swaps in with no loader frame), else why
  /// there are none, in the same place at the loading chart's very size, so nothing under the
  /// chart moves between candles, loading and these states.
  @ViewBuilder
  private var notDrawn: some View {
    if chart.replay.isOpen {
      notReplayed
    } else if let failure = chart.range == .oneDay ? chart.barsFailure : chart.rangeFailure {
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

  /// What stands in the chart's place while a day to replay is read, and why it is not played.
  @ViewBuilder
  private var notReplayed: some View {
    switch chart.replay.phase {
    case .failed(let cause):
      inSlot { UnavailableState(ReplayWords.failed, message: ReplayWords.tryAnother, cause: cause) }
    case .empty:
      inSlot {
        ContentUnavailableView {
          Label { Text(ChartText.noBarsTitle) } icon: { Image(systemName: "chart.bar.xaxis") }
        } description: {
          Text(ReplayWords.noBars)
        }
      }
    case .closed, .loading, .open:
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

  /// The chart while its bars load (mockup v102, loader E): the chart's own card with the price
  /// pane's grid, a faint candle silhouette that builds in left to right with its volume, the
  /// price and time axes, and every enabled study pane, as skeleton in the chart's own sizes;
  /// "Loading ABCD · 1 min bars" on the readout's line. Nothing real until the bars are read.
  private var loadingView: some View {
    LoadingChart(
      caption: chart.symbol.map {
        ChartText.loadingBars($0, interval: String(localized: ChartFormat.title(chart.timeframe)))
      } ?? L10n.Common.loading,
      lines: lines, timeframe: chart.timeframe, framed: framed)
  }
}

/// Keeps a chart's candles current while it is on screen: today's again and again, a range beyond a
/// day, the bot's newest minutes, and the older pages a scroll back reaches. One of two charts takes
/// its own.
struct ChartFeeds: ViewModifier {
  @Environment(AppModel.self) private var app
  let chart: ChartModel
  let viewport: ChartViewport

  func body(content: Content) -> some View {
    content
      .task(id: liveKey) { await followToday() }
      .task(id: rangeKey) { await followRange() }
      .task(id: liveMinutesKey) {
        if let url = app.connection.url { await chart.followLiveMinutes(url) } else { chart.forgetLiveMinutes() }
      }
      // Scrolled back to within a screen of the first candle (never while fitted, which shows them
      // all): the page before it is read and put in front, beyond one day.
      .onChange(of: viewport.scroll) {
        guard chart.hasOlder, !viewport.isFitted, let drawn = chart.drawnSeries, viewport.nearsStart(drawn),
          let url = app.connection.url else { return }
        Task { await chart.loadOlder(url) }
      }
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

  /// Changes whenever another symbol, range or interval beyond one day, or another recorded day the
  /// range ends on, is chosen.
  private var rangeKey: RangeKey {
    RangeKey(
      url: app.connection.url, symbol: chart.symbol, range: chart.range, timeframe: chart.timeframe, pastDay: chart.pastDay)
  }

  private struct RangeKey: Hashable {
    let url: URL?
    let symbol: String?
    let range: ChartRange
    let timeframe: Timeframe
    let pastDay: WireDate?
  }

  /// Read the candles of a range beyond one day; while they are intraday (five sessions), read
  /// them again now and then so today's last candle stays current.
  private func followRange() async {
    guard chart.range != .oneDay, let url = app.connection.url else { return }
    repeat {
      await chart.loadRange(url)
      guard chart.pastDay == nil, chart.timeframe.isIntraday else { return }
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

/// The Chart tab while its bars load (see `ChartSlot.loadingView`): the chart's own card in the
/// chart's own sizes (`CandleChart`): the readout's line with the caption, the legend's line when
/// the chart draws one, the price pane and every enabled study pane, so the chart takes its place
/// without a jump.
private struct LoadingChart: View {
  let caption: LocalizedStringResource
  let lines: CandleChart.Lines
  /// The chosen interval, which the legend's lines depend on.
  let timeframe: Timeframe
  /// Whether the chart has a card of its own, else fills the height it is given (`CandleChart`).
  let framed: Bool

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
        // As the chart: the standard heights in its card, else those the room gives.
        if framed {
          panes(PaneHeights())
        } else {
          GeometryReader { proxy in
            panes(FullChartFit.heights(room: proxy.size.height, panes: lines.panes.count))
          }
        }
      }
    }
    .padding(framed ? Tokens.Space.l : .zero)
    .tickrCard(tint: framed ? nil : .clear, fill: framed ? Palette.surface : .clear)
    .dynamicTypeSize(...CandleChart.largestText)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(caption))
    .accessibilityAddTraits(.updatesFrequently)
  }

  private func panes(_ heights: PaneHeights) -> some View {
    VStack(spacing: 0) {
      SkeletonCandles(candles: Self.candles, rows: Self.rows, columns: Self.columns,
        axisWidth: CandleChart.axisLabelWidth, showsTime: true, volume: lines.volume, builds: true)
        .frame(height: heights.price)
      ForEach(lines.panes, id: \.self) { _ in
        SkeletonPane(axisWidth: CandleChart.axisLabelWidth)
          .frame(height: heights.pane)
          .overlay(alignment: .top) { SkeletonGridLine() }
      }
    }
  }
}

/// Height of each of two charts one over the other, grown with their labels' text.
private struct StackedHeight: ViewModifier {
  let isStacked: Bool
  @ScaledMetric(relativeTo: .caption2) private var height = Tokens.TwoCharts.stacked

  func body(content: Content) -> some View { content.frame(height: isStacked ? height : nil) }
}

extension View {
  /// The height of one of two charts one over the other while `isStacked`. It stops growing where the
  /// charts' text does (`CandleChart.largestText`), and so does the text of what stands in a chart's
  /// place. Otherwise both the height and the text size are left alone.
  func stackedHeight(_ isStacked: Bool) -> some View {
    modifier(StackedHeight(isStacked: isStacked))
      .dynamicTypeSize(...(isStacked ? CandleChart.largestText : .accessibility5))
  }
}
