import Observation
import SwiftUI
import TickrDesign
import TickrKit

/// The second of two charts on the Chart screen: its own symbol, period, chart type and window, of
/// the day the first one shows.
@MainActor @Observable
final class SecondChart {
  let chart: ChartModel
  /// The crosshair the two share.
  let link = ChartSync()
  let pointer = ChartPointer()
  private(set) var isOpen = false
  /// The period row, the chart type and the zoom act on it, not on the first chart.
  var isActive = false
  var symbol: String? { didSet { if symbol != oldValue { opensAnew() } } }
  private(set) var period = ChartPeriod.minutes(.m5)
  /// The minutes chip's last choice, kept while a longer period is shown.
  private(set) var minutes = Timeframe.m5
  var kind = ChartKind.candles
  var viewport = Viewport.opening

  init(chart: ChartModel) { self.chart = chart }

  /// Opens on `symbol` in five-minute candles, or one-minute ones beside a first chart of five.
  func open(_ symbol: String, beside first: ChartPeriod?) {
    self.symbol = symbol
    choose(.minutes(first == .minutes(.m5) ? .m1 : .m5))
    isActive = false
    isOpen = true
  }

  func close() {
    isOpen = false
    isActive = false
    opensAnew()
    // Read anew the next time: the first chart may draw on the same symbol meanwhile.
    chart.drawings.show(nil, period.timeframe)
  }

  func choose(_ period: ChartPeriod) {
    if case .minutes(let timeframe) = period { minutes = timeframe }
    guard period != self.period else { return }
    self.period = period
    opensAnew()
  }

  /// The whole range with nothing pointed: the candles under the pointer are others.
  func opensAnew() {
    viewport = Viewport.opening
    pointer.unpin()
    pointer.index = nil
  }

  /// The candles of `reading`; nil while none of its symbol are read.
  func plot(_ reading: ChartReading, today: SessionSpan?) -> ChartPlot? {
    guard isOpen, let symbol = reading.symbol, chart.holds(symbol) else { return nil }
    return chart.plot(timeframe: reading.interval, range: reading.range, today: today, through: reading.through)
  }
}

/// The second chart's candles under their readout, or why there are none, kept current while it is
/// on screen.
struct SecondChartView: View {
  @Environment(AppModel.self) private var model
  @Bindable var second: SecondChart
  let reading: ChartReading
  /// Today's session while the shown day is today (`ChartView.todaySession`).
  let today: SessionSpan?
  let lines: ChartLines
  /// The trades and the decisions, and the position's lines, are drawn on a one-day chart.
  let marks: Bool
  let orderLines: Bool
  /// How many times the link came back over a failed read.
  @State private var recoveries = 0

  private var chart: ChartModel { second.chart }
  private var plot: ChartPlot? { second.plot(reading, today: today) }
  private var showsDay: Bool { reading.range == .oneDay }

  private struct LoadKey: Equatable {
    let reading: ChartReading
    let recoveries: Int
  }

  private struct LiveMinutesKey: Hashable {
    let endpoint: APIClient.Endpoint
    let symbol: String?
    let live: Bool
  }

  var body: some View {
    VStack(spacing: .zero) {
      HalfReadout(plot: plot, pointer: second.pointer, loading: loading)
      content.padding(.horizontal, Tokens.Space.s)
    }
    .task(id: LoadKey(reading: reading, recoveries: recoveries)) {
      _ = chart.begin(reading)
      chart.hasSymbol = reading.symbol != nil
      await chart.keepReading(reading)
    }
    .task(id: LiveMinutesKey(endpoint: reading.endpoint, symbol: reading.symbol, live: reading.live)) {
      guard reading.live, let symbol = reading.symbol else {
        chart.forgetLiveMinutes()
        return
      }
      await chart.followLiveMinutes(endpoint: reading.endpoint, symbol: symbol)
    }
    .onChange(of: reading.day) { second.opensAnew() }
    .onChange(of: reading, initial: true) { _, shown in chart.drawings.show(shown.symbol, shown.interval) }
    // Back from a cut: a read that failed while the link was down is done again at once.
    .onChange(of: model.connectionState.failure == nil) { _, up in
      if up, chart.error != nil { recoveries += 1 }
    }
    .onChange(of: second.viewport.position) {
      let reading = self.reading, plot = self.plot, window = second.viewport
      Task {
        guard let shift = await chart.readOlder(reading, shown: plot, in: window) else { return }
        second.viewport.move(by: shift)
      }
    }
  }

  @ViewBuilder private var content: some View {
    if let symbol = reading.symbol, let plot {
      CandleChart(
        plot: plot, lines: lines,
        marks: showsDay && marks ? ChartMarkers.marks(trades: trades, place: plot.drawnTime) : [],
        levels: showsDay && orderLines ? ChartMarkers.levels(holding: holding, place: plot.drawnTime) : [],
        decisions: showsDay && marks
          ? ChartMarkers.decisionMarks(decisions: chart.decisions?.decisions ?? [], real: plot.real,
            fills: EntryFill.all(trades: trades, position: reading.live ? position?.position : nil),
            place: plot.drawnTime) : [],
        live: reading.live && (showsDay || reading.interval.isIntraday),
        livePrice: livePrice,
        currentPrice: { [model, symbol] in ChartView.livePrice(of: symbol, in: model) },
        closesAt: chart.formingClosesAt(plot), botClockOffset: model.botClockOffset,
        // The tools work on the first chart, and the panes close there.
        viewport: $second.viewport, pointer: second.pointer, drawings: chart.drawings, comparison: nil, closePane: nil)
        .equatable()
        .id(ChartID(symbol: symbol, day: reading.day, timeframe: reading.interval, range: reading.range, replayed: false))
    } else if let error = chart.error {
      ChartStateSlot(studies: studies) {
        UnavailableState(L10n.Chart.barsUnavailable,
          message: showsDay ? L10n.Chart.barsUnavailableDetail : L10n.Chart.candlesUnavailableDetail, cause: error)
      }
    } else if let symbol = reading.symbol, loading {
      AfterGrace {
        LoadingChart(
          caption: L10n.Chart.loadingBars(symbol, interval: String(localized: ChartView.title(reading.interval))),
          studies: studies)
      }
    } else {
      ChartStateSlot(studies: studies) {
        ChartEmpty(title: L10n.Chart.noBars,
          detail: !showsDay ? chart.rangeCause.map { L10n.Chart.noCandlesDetail($0) } ?? L10n.Chart.noBarsDetail
            : L10n.Chart.noBarsDetail,
          symbol: "chart.bar.xaxis")
      }
    }
  }

  /// Study panes under the price: the volume alone.
  private var studies: Int { lines.volume ? 1 : 0 }

  private var loading: Bool {
    guard let symbol = reading.symbol, plot == nil, chart.error == nil else { return false }
    return chart.loading || !chart.holds(symbol) || !chart.hasRead(timeframe: reading.interval, range: reading.range)
  }

  private var trades: [DayTrade] { model.shownTrades.filter { $0.symbol == reading.symbol } }
  private var position: PositionRow? { model.positions.first { $0.id == reading.symbol } }
  private var holding: ChartHolding? {
    position.map { ChartHolding($0.position, in: model.status, current: model.standingStatus != nil) }
  }

  private var livePrice: Double? { ChartView.livePrice(of: reading.symbol, in: model) }
}

/// The pointed candle's values over one of two charts; it keeps its place while there are none.
struct HalfReadout: View {
  let plot: ChartPlot?
  let pointer: ChartPointer
  let loading: Bool

  var body: some View {
    ZStack(alignment: .leading) {
      if let plot {
        ChartReadout(plot: plot, pointer: pointer)
      } else {
        ReadoutSkeleton()
          .opacity(loading ? 1 : 0)
      }
    }
    .padding(.horizontal, Tokens.Space.m)
    .padding(.vertical, Tokens.Space.xs)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// Points both charts at the same moment: the candle one of them points at by itself shows in the
/// other, unless a click holds the other's crosshair. It alone reads the two pointers, so a move
/// redraws no more than the crosshairs.
struct PointerLink: View {
  let link: ChartSync
  let first: ChartPointer
  let second: ChartPointer
  let plot: ChartPlot?
  let other: ChartPlot?
  /// The candle last shown in each chart for the other one: no move of its own.
  @State private var placed: [ChartSync.Half: Int?] = [:]

  var body: some View {
    Color.clear
      .onChange(of: first.index) { _, index in lead(.first, index, plot, to: second, other) }
      .onChange(of: second.index) { _, index in lead(.second, index, other, to: first, plot) }
  }

  private func lead(
    _ half: ChartSync.Half, _ index: Int?, _ plot: ChartPlot?, to follower: ChartPointer, _ shown: ChartPlot?
  ) {
    guard placed[half] != .some(index) else { return }
    placed.removeValue(forKey: half)
    let candle = index.flatMap { index in
      plot.flatMap { $0.timeframe.isIntraday && $0.real.indices.contains(index) ? $0.real[index] : nil }
    }
    link.point(candle?.start, in: half)
    guard !follower.pinned else { return }
    let otherHalf: ChartSync.Half = half == .first ? .second : .first
    let next = shown.flatMap { link.index(in: $0.real, $0.timeframe, of: otherHalf) }
    placed.updateValue(next, forKey: otherHalf)
    if follower.index != next { follower.index = next }
  }
}
