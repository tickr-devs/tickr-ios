import SwiftUI
import TickrDesign
import TickrKit

/// The chart tools (the design's popover "Chart tools"): Indicators, which opens the indicators in
/// place, then switches for the order lines, the bot's trades, the high and low marks and the
/// volume, then Back to live. The switches are the chart's own settings (`ChartView.Keys`).
struct ChartToolsPanel: View {
  /// The trades and the order lines belong to one day: off over longer periods.
  let showsDay: Bool
  /// Back to the opening view with the newest candle; nil while there is nothing to go back to.
  let backToLive: (@MainActor () -> Void)?
  let close: @MainActor () -> Void
  @State private var showsIndicators = false
  @AppStorage(ChartView.Keys.vwap) private var vwap = true
  @AppStorage(ChartView.Keys.fastEMA) private var fastEMA = true
  @AppStorage(ChartView.Keys.slowEMA) private var slowEMA = true
  @AppStorage(ChartView.Keys.movingAverages) private var movingAverages = false
  @AppStorage(ChartView.Keys.bollinger) private var bollinger = false
  @AppStorage(ChartView.Keys.volume) private var volume = true
  @AppStorage(ChartView.Keys.atr) private var atr = false
  @AppStorage(ChartView.Keys.macd) private var macd = false
  @AppStorage(ChartView.Keys.rsi) private var rsi = true
  @AppStorage(ChartView.Keys.stochastic) private var stochastic = false
  @AppStorage(ChartView.Keys.obv) private var obv = false
  @AppStorage(ChartView.Keys.orderLines) private var orderLines = true
  @AppStorage(ChartView.Keys.marks) private var marks = true
  @AppStorage(ChartView.Keys.extremes) private var extremes = true

  var body: some View {
    if showsIndicators {
      ChoicePanel(title: L10n.Chart.indicators, popover: true, close: close, back: (label: L10n.Chart.toolsBack, action: {
        withAnimation(Tokens.Motion.quick) { showsIndicators = false }
      })) {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          group(L10n.Chart.panes) {
            TickrDesign.SwitchRow(L10n.Chart.macd, isOn: $macd)
            TickrDesign.SwitchRow(L10n.Chart.stochastic, isOn: $stochastic)
            TickrDesign.SwitchRow(L10n.Chart.rsiChip, isOn: $rsi)
            TickrDesign.SwitchRow(L10n.Chart.atrChip, isOn: $atr)
            TickrDesign.SwitchRow(L10n.Chart.obv, isOn: $obv)
          }
          group(L10n.Chart.onPrice) {
            TickrDesign.SwitchRow(L10n.Chart.vwap, isOn: $vwap)
            TickrDesign.SwitchRow(L10n.Chart.ema(Indicators.fastEMAPeriod), isOn: $fastEMA)
            TickrDesign.SwitchRow(L10n.Chart.ema(Indicators.slowEMAPeriod), isOn: $slowEMA)
            TickrDesign.SwitchRow(L10n.Chart.movingAverageChip, isOn: $movingAverages)
            TickrDesign.SwitchRow(L10n.Chart.bollinger, isOn: $bollinger)
          }
        }
      }
    } else {
      ChoicePanel(title: L10n.Chart.tools, popover: true, close: close) {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          ActionRow(L10n.Chart.indicators, detail: L10n.Chart.indicatorsOn(indicatorsOn), symbol: Symbols.next) {
            withAnimation(Tokens.Motion.quick) { showsIndicators = true }
          }
          TickrDesign.SwitchRow(L10n.Chart.orderLines, detail: L10n.Chart.orderLinesDetail, isOn: $orderLines)
            .disabled(!showsDay)
          TickrDesign.SwitchRow(L10n.Chart.tradesChip, detail: L10n.Chart.tradesDetail, isOn: $marks)
            .disabled(!showsDay)
          TickrDesign.SwitchRow(L10n.Chart.highLow, detail: L10n.Chart.highLowDetail, isOn: $extremes)
          TickrDesign.SwitchRow(L10n.Chart.volume, detail: L10n.Chart.volumeDetail, isOn: $volume)
          if let backToLive {
            ActionRow(L10n.Chart.backToLive, detail: L10n.Chart.backToLiveDetail, symbol: Self.liveSymbol,
              action: backToLive)
          }
        }
      }
    }
  }

  /// Indicators drawn now, on the price and in panes.
  private var indicatorsOn: Int {
    [macd, stochastic, rsi, atr, obv, vwap, fastEMA, slowEMA, movingAverages, bollinger].filter { $0 }.count
  }

  /// A group's heading ("Panes", "On price"), then its rows.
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
