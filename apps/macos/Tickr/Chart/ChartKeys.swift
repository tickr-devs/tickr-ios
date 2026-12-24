import Foundation

/// Settings keys of the chart's choices; Trades sets `symbol` for "Show on Chart". The
/// iPhone's Chart tab keeps its lines and panes under the same keys, so a folding phone draws the
/// same ones in both layouts.
public enum ChartKeys {
  /// The symbol the chart shows.
  public static let symbol = "chart.symbol"
  /// The candle timeframe.
  public static let timeframe = "chart.timeframe"
  /// How far back the chart reaches.
  public static let range = "chart.range"
  /// The minutes chip's candle length.
  public static let minutes = "chart.minutes"
  /// Whether the VWAP line is drawn.
  public static let vwap = "chart.vwap"
  /// Whether the fast EMA line is drawn.
  public static let fastEMA = "chart.emaFast"
  /// Whether the slow EMA line is drawn.
  public static let slowEMA = "chart.emaSlow"
  /// Whether the volume pane is shown.
  public static let volume = "chart.volume"
  /// Whether the ATR pane is shown.
  public static let atr = "chart.atr"
  /// The chart type (`ChartKind`), stored by its raw value.
  public static let style = "chart.style"
  /// Whether the moving-average lines are drawn.
  public static let movingAverages = "chart.movingAverages"
  /// Whether the Bollinger bands are drawn.
  public static let bollinger = "chart.bollinger"
  /// Whether the MACD pane is shown.
  public static let macd = "chart.macd"
  /// Whether the RSI pane is shown.
  public static let rsi = "chart.rsi"
  /// Whether the stochastic pane is shown.
  public static let stochastic = "chart.stochastic"
  /// Whether the on-balance volume pane is shown.
  public static let obv = "chart.obv"
  /// Whether the trades and the decisions are drawn on the price pane.
  public static let marks = "chart.marks"
  /// Whether the open position's entry and stop lines are drawn, labeled.
  public static let orderLines = "chart.orderLines"
  /// Whether the highest and lowest price on screen are marked.
  public static let extremes = "chart.extremes"
  /// Whether the rail (symbols, the explain card, the position) is shown beside the chart.
  public static let decisions = "chart.decisions"
  /// Whether the whole-screen chart's side column is open.
  public static let fullSide = "chart.full.side"

  /// The lines a device draws until the person chooses: the slow EMA and the RSI pane are off on a
  /// phone, folded or not, and on where the screen is always large.
  public static func registerDefaults(phone: Bool, in defaults: UserDefaults = .standard) {
    defaults.register(defaults: [slowEMA: !phone, rsi: !phone])
  }
}
