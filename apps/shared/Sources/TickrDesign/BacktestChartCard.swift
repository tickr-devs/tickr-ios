import SwiftUI
import TickrKit

/// One stock's simulated day: its name and rise, the indicators with their ticks, the chart and the
/// day's player.
public struct BacktestChartCard: View {
  @Binding var chart: BacktestChart
  /// The Mac and the iPad; the chart then takes the height it is offered.
  let wide: Bool
  /// The set buys or sells by the two averages.
  let averages: Bool

  public init(chart: Binding<BacktestChart>, wide: Bool, averages: Bool) {
    _chart = chart
    self.wide = wide
    self.averages = averages
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      Group {
        header
        BacktestSignals(chart: $chart, wide: wide)
      }
      .padding(.horizontal, Tokens.Space.m)
      BacktestPlotView(chart: $chart, averages: averages, height: wide ? nil : Tokens.Backtest.plotHeight)
      Divider().overlay(Palette.separator)
      ReplayBar(player: $chart.player, wide: wide, done: nil)
        .padding(.horizontal, Tokens.Space.m)
    }
    .padding(.vertical, Tokens.Space.m)
    .tickrCard()
    .task(id: chart.player.pace) { await play() }
  }

  /// The day moves on while it plays, at its speed.
  private func play() async {
    let clock = ContinuousClock()
    var last = clock.now
    while chart.player.playing, !Task.isCancelled {
      try? await clock.sleep(for: .seconds(1 / Double(max(chart.player.speed, 1))))
      guard !Task.isCancelled else { return }
      let now = clock.now
      chart.player.advance(last.duration(to: now) / .seconds(1))
      last = now
    }
  }

  private var header: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.s) {
        name
        Spacer(minLength: Tokens.Space.s)
        zoom
      }
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        name
        zoom
      }
    }
  }

  private var name: some View {
    let source = chart.stock.source
    return HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      Text(verbatim: source.symbol)
        .font(Tokens.Typography.quote)
        .foregroundStyle(Palette.textPrimary)
      if wide {
        Text(verbatim: Money.price(source.close.value))
          .font(Tokens.Typography.calloutMono)
          .foregroundStyle(Palette.textPrimary)
      }
      Text(verbatim: Percent.signed(points: source.changePercent.value, fractionDigits: Percent.moverDigits))
        .font(Tokens.Typography.calloutMono)
        .foregroundStyle(Palette.result(source.changePercent.value))
    }
    .fixedSize()
    .accessibilityElement(children: .combine)
  }

  private var zoom: some View {
    HStack(spacing: Tokens.Space.s) {
      SegmentSwitch(options: [
        (BacktestChart.Zoom.trade, Text(chart.trades.isEmpty ? BacktestText.near : BacktestText.trade)),
        (.day, Text(BacktestText.wholeDay)),
      ], selection: Binding(get: { chart.zoom }, set: { chart.fit($0) }), fit: true, identifier: BacktestID.zoom)
      button(BacktestSymbols.zoomOut, BacktestText.zoomOut) { chart.zoomOut() }.disabled(!chart.canZoomOut)
      button(BacktestSymbols.zoomIn, BacktestText.zoomIn) { chart.zoomIn() }.disabled(!chart.canZoomIn)
    }
  }

  private func button(
    _ symbol: String, _ name: LocalizedStringResource, action: @escaping @MainActor () -> Void
  ) -> some View {
    Button(action: action) { Image(systemName: symbol) }
      .buttonStyle(.icon(compact: true))
      .accessibilityLabel(Text(name))
      .help(Text(name))
  }
}
