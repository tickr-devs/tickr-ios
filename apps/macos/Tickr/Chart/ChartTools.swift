import SwiftUI
import TickrDesign
import TickrKit

/// The chart tools (the design's popover "Chart tools"): the tools that take the period row's place (drawing, the
/// replay of a day) and the comparison of symbols, which opens in place as Indicators under them, then switches for the order lines, the bot's trades, the high and low marks and the
/// volume, then Back to live. The switches are the chart's own settings (`ChartView.Keys`).
struct ChartToolsPanel: View {
  /// In a popover (the Mac, a regular-width iPad), not a bottom sheet.
  let popover: Bool
  /// The trades and the order lines belong to one day: off over longer periods.
  let showsDay: Bool
  /// The symbol's drawings: words show when they cannot be read.
  let drawings: DrawingSession
  /// The symbols compared, those offered, and the chart's own.
  let comparison: ComparisonSession
  let symbols: [String]
  let symbol: String?
  /// Opens the drawing tool; nil leaves its cell out, as there are no candles to draw on.
  let draw: (@MainActor () -> Void)?
  /// Opens the second chart, or closes it; nil leaves its cell out, as no symbol is shown.
  let two: (@MainActor () -> Void)?
  /// The second chart is open.
  let hasTwo: Bool
  /// Opens the replay; nil leaves its cell out, as there is no day to replay.
  let replay: (@MainActor () -> Void)?
  /// Back to the opening view with the newest candle; nil off the live day or at the opening view.
  let backToLive: (@MainActor () -> Void)?
  let close: @MainActor () -> Void
  @State private var showsIndicators = false
  @State private var showsComparison = false
  @Environment(\.dynamicTypeSize) private var typeSize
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
      ChoicePanel(title: L10n.Chart.indicators, popover: popover, close: close, back: (label: L10n.Chart.toolsBack, action: {
        withAnimation(Tokens.Motion.quick) { showsIndicators = false }
      })) {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          group(L10n.Chart.panes) {
            TickrDesign.SwitchRow(L10n.Chart.macd,
              detail: L10n.Chart.macdHelp(Studies.macdFast, Studies.macdSlow, Studies.macdSignal), isOn: $macd)
            TickrDesign.SwitchRow(L10n.Chart.stochastic,
              detail: L10n.Chart.stochasticHelp(Studies.stochasticPeriod, Studies.stochasticSmoothing), isOn: $stochastic)
            TickrDesign.SwitchRow(L10n.Chart.rsiChip, detail: L10n.Chart.rsiHelp(Studies.rsiPeriod), isOn: $rsi)
            TickrDesign.SwitchRow(L10n.Chart.atrChip, detail: L10n.Chart.atr(Indicators.atrPeriod), isOn: $atr)
            TickrDesign.SwitchRow(L10n.Chart.obv, detail: L10n.Chart.obvHelp, isOn: $obv)
          }
          group(L10n.Chart.onPrice) {
            TickrDesign.SwitchRow(L10n.Chart.vwap, detail: L10n.Chart.vwapHelp, isOn: $vwap)
            TickrDesign.SwitchRow(L10n.Chart.ema(Indicators.fastEMAPeriod),
              detail: L10n.Chart.emaHelp(Indicators.fastEMAPeriod), isOn: $fastEMA)
            TickrDesign.SwitchRow(L10n.Chart.ema(Indicators.slowEMAPeriod),
              detail: L10n.Chart.emaHelp(Indicators.slowEMAPeriod), isOn: $slowEMA)
            TickrDesign.SwitchRow(L10n.Chart.movingAverageChip, detail: L10n.Chart.movingAverageHelp, isOn: $movingAverages)
            TickrDesign.SwitchRow(L10n.Chart.bollinger,
              detail: L10n.Chart.bollingerHelp(Studies.bollingerPeriod), isOn: $bollinger)
          }
        }
      }
    } else if showsComparison {
      ComparisonPanel(session: comparison, symbols: symbols, shown: symbol, popover: popover,
        close: close, back: (label: L10n.Chart.toolsBack, action: {
          withAnimation(Tokens.Motion.quick) { showsComparison = false }
        }))
    } else {
      ChoicePanel(title: L10n.Chart.tools, popover: popover, close: close) {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          cells {
            if let draw {
              ChoiceCell(DrawingWords.title, action: draw) {
                Image(systemName: DrawingSymbols.open)
                  .font(Tokens.Typography.headerSymbol)
              }
              .accessibilityIdentifier(DrawingBar.openID)
            }
            ChoiceCell(ComparisonWords.title, chosen: comparison.isOpen, action: compare) {
              Image(systemName: ComparisonLook.symbol)
                .font(Tokens.Typography.headerSymbol)
            }
            .accessibilityIdentifier(ComparisonPanel.openID)
            if let two {
              ChoiceCell(TwoChartsWords.title, chosen: hasTwo, action: two) {
                TwoChartsSymbols.open
                  .font(Tokens.Typography.headerSymbol)
              }
              .accessibilityIdentifier(TwoChartsID.open)
            }
            if let replay {
              ChoiceCell(ReplayWords.title, action: replay) {
                Image(systemName: ReplaySymbols.open)
                  .font(Tokens.Typography.headerSymbol)
              }
              .accessibilityIdentifier(ReplayID.open)
            }
          }
          DrawingsUnreadable(drawings)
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
