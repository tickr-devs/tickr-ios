import SwiftUI
import TickrKit

/// The Backtest chart itself: the candle under the finger or pointer read out above it, candles,
/// volume, VWAP and the averages, the trades with the chosen one's stop, and the stretches on which
/// the chosen indicator held. A drag moves the day, a pinch zooms, a tap picks a candle and the
/// stretch under it.
public struct BacktestPlotView: View {
  @Binding var chart: BacktestChart
  /// The set buys or sells by the two averages: they are drawn.
  let averages: Bool
  /// The plot's height; nil takes what is offered.
  let height: CGFloat?
  @State private var size = CGSize.zero
  /// The place pointed at, on the plot.
  @State private var pointed: CGPoint?
  /// The part shown as a drag or a pinch began.
  @State private var held: ClosedRange<Date>?
  @State private var dragged: CGFloat = .zero
  @ScaledMetric(relativeTo: .caption2) private var scale = Tokens.Backtest.scaleWidth
  @ScaledMetric(relativeTo: .caption2) private var times = Tokens.Backtest.timesHeight
  @ScaledMetric(relativeTo: .caption2) private var note = Tokens.Backtest.noteRoom

  public init(chart: Binding<BacktestChart>, averages: Bool, height: CGFloat? = nil) {
    _chart = chart
    self.averages = averages
    self.height = height
  }

  public var body: some View {
    let plot = self.plot
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      if let plot, let candle = pointed.flatMap({ plot.candle(at: $0.x) }) ?? plot.candles.last {
        BacktestReadout(candle: candle, minutes: plot.minutes, vwap: value(chart.stock.vwap, candle))
          .padding(.horizontal, Tokens.Space.m)
      }
      Canvas { context, _ in
        guard let plot else { return }
        BacktestDrawing(plot: plot, averages: averages, pointed: pointed).draw(in: &context)
      }
      .frame(height: height)
      .frame(minHeight: Tokens.Backtest.plotLeast)
      .onGeometryChange(for: CGSize.self, of: { $0.size }, action: { size = $0 })
      .contentShape(.rect)
      .modifier(BacktestPan(moved: pan, ended: endPan))
      .simultaneousGesture(pinch)
      .simultaneousGesture(SpatialTapGesture().onEnded { tap($0.location, plot) })
      .onContinuousHover { phase in
        switch phase {
        case .active(let place): pointed = place
        case .ended: pointed = nil
        }
      }
      .accessibilityElement()
      .accessibilityLabel(Text(spoken))
      .accessibilityIdentifier(BacktestID.plot)
    }
    .onChange(of: chart.stock) { pointed = nil }
  }

  private var plot: BacktestPlot? {
    BacktestPlot(chart, size: size, room: .init(scale: scale, times: times, note: note), averages: averages)
  }

  private var spoken: LocalizedStringResource {
    BacktestText.chartSpoken(chart.stock.source.symbol, DayText.day(chart.stock.source.day))
  }

  private func value(_ line: [Double], _ candle: BacktestStock.Bar) -> Double? {
    line.indices.contains(candle.last) ? line[candle.last] : nil
  }

  private func tap(_ place: CGPoint, _ plot: BacktestPlot?) {
    guard let plot else { return }
    pointed = place
    chart.chooseSpan(at: plot.time(at: place.x), slack: plot.seconds(Tokens.Backtest.tapReach))
  }

  private func pan(_ distance: CGFloat) {
    guard let plot else { return }
    pointed = nil
    chart.pan(by: -plot.seconds(distance - dragged))
    dragged = distance
  }

  private func endPan() { dragged = .zero }

  private var pinch: some Gesture {
    MagnifyGesture()
      .onChanged { value in
        let start = held ?? chart.range
        held = start
        pointed = nil
        chart.zoom(from: start, by: 1 / value.magnification, around: value.startAnchor.x)
      }
      .onEnded { _ in held = nil }
  }
}

/// A sideways drag over the chart; the page under it still scrolls by its other drags.
private struct BacktestPan: ViewModifier {
  let moved: @MainActor (CGFloat) -> Void
  let ended: @MainActor () -> Void

  func body(content: Content) -> some View {
    #if os(iOS)
    content.gesture(SidewaysPan(moved: moved, ended: { _ in ended() }, cancelled: ended))
    #else
    content.gesture(DragGesture().onChanged { moved($0.translation.width) }.onEnded { _ in ended() })
    #endif
  }
}

/// "19:55 · 5 min  O 114.75  H 114.90  L 114.75  C 114.90  Vol 2.9K  VWAP 111.31".
struct BacktestReadout: View {
  let candle: BacktestStock.Bar
  let minutes: Int
  let vwap: Double?

  var body: some View {
    ChipFlow(spacing: Tokens.Space.s) {
      Text(minutes > 1 ? BacktestText.candle(ClockText.minutes(candle.start), "\(minutes)")
        : BacktestText.candleMinute(ClockText.minutes(candle.start)))
        .foregroundStyle(Palette.textTertiary)
      figure(BacktestText.openShort, Money.price(candle.open))
      figure(BacktestText.highShort, Money.price(candle.high))
      figure(BacktestText.lowShort, Money.price(candle.low))
      figure(BacktestText.closeShort, Money.price(candle.close))
      figure(BacktestText.volumeShort, Volume.compact(candle.volume))
      if let vwap {
        figure(BacktestText.vwapShort, Money.price(vwap), Palette.warningText)
      }
    }
    .font(Tokens.Typography.annotation)
    .accessibilityElement(children: .combine)
  }

  private func figure(_ name: LocalizedStringResource, _ value: String, _ color: Color? = nil) -> some View {
    HStack(spacing: Tokens.Space.xs) {
      Text(name).foregroundStyle(color ?? Palette.textTertiary)
      Text(verbatim: value).fontWeight(.semibold).foregroundStyle(color ?? Palette.textPrimary)
    }
    .fixedSize()
  }
}

/// Accessibility ids of the Backtest's parts, for the UI tests.
public enum BacktestID {
  /// The chart of the day.
  static let plot = "backtest.chart.plot"
  /// An indicator's button.
  static let signal = "backtest.chart.signal"
  /// The button between the trade and the whole day.
  static let zoom = "backtest.chart.zoom"
  /// A set of rules, a day, a filter of the day's list, a stock of it and a trade of the result.
  static let set = "backtest.set"
  static let day = "backtest.day"
  static let filter = "backtest.filter"
  static let stock = "backtest.stock"
  static let trade = "backtest.trade"
  /// The chosen days, and the day, the result and the rules side by side.
  public static let period = "backtest.period"
  public static let part = "backtest.part"
  /// The button that opens the chat with the AI, the chat, a question to start with, its message
  /// field with the buttons beside it, and the way to proposed rules.
  public static let askAi = "backtest.ai.ask"
  public static let ai = "backtest.ai"
  static let aiQuestion = "backtest.ai.question"
  static let aiMessage = "backtest.ai.message"
  static let aiDictate = "backtest.ai.dictate"
  static let aiSend = "backtest.ai.send"
  static let aiOpen = "backtest.ai.open"
}
