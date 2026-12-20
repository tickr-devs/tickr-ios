import Foundation

/// How the chart draws prices: a line of closes (bare, filled, or around a baseline) or one mark
/// per candle (candles, hollow candles, Heikin Ashi candles, OHLC bars, coloured OHLC bars). Raw
/// values are the Mac's stored setting (`candles` and `line` as before the other types).
public enum ChartKind: String, CaseIterable, Sendable {
  case line
  case area
  case baseline
  case candles
  case hollowCandles
  case heikinAshi
  case bars
  case coloredBars

  /// Draws a line of closes rather than one mark per candle.
  public var drawsLine: Bool {
    switch self {
    case .line, .area, .baseline: true
    case .candles, .hollowCandles, .heikinAshi, .bars, .coloredBars: false
    }
  }

  /// The candles as this kind draws them: Heikin Ashi's own (`Studies.heikinAshi`), else the
  /// candles themselves.
  public func drawn(_ candles: [Candle]) -> [Candle] {
    self == .heikinAshi ? Studies.heikinAshi(candles) : candles
  }

  /// Its name in the chart-type choice.
  public var title: LocalizedStringResource {
    switch self {
    case .line: ChartKindWords.line
    case .area: ChartKindWords.area
    case .baseline: ChartKindWords.baseline
    case .candles: ChartKindWords.candles
    case .hollowCandles: ChartKindWords.hollowCandles
    case .heikinAshi: ChartKindWords.heikinAshi
    case .bars: ChartKindWords.bars
    case .coloredBars: ChartKindWords.coloredBars
    }
  }
}
