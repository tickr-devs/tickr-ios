import Foundation
import TickrKit
import TickrScreens

/// The chart's lines and panes kept on the device under the keys of the large screens' chart
/// (`ChartKeys`): a folding phone shows the same ones in both layouts, and the next launch too.
extension CandleChart.Lines {
  /// Each switch with its key.
  private static var switches: [(key: String, value: WritableKeyPath<Self, Bool>)] {
    [
      (ChartKeys.vwap, \.vwap), (ChartKeys.fastEMA, \.fastEMA), (ChartKeys.slowEMA, \.slowEMA),
      (ChartKeys.movingAverages, \.movingAverages), (ChartKeys.bollinger, \.bollinger),
      (ChartKeys.volume, \.volume), (ChartKeys.macd, \.macd), (ChartKeys.stochastic, \.stochastic),
      (ChartKeys.rsi, \.rsi), (ChartKeys.atr, \.atr), (ChartKeys.obv, \.obv),
      (ChartKeys.orderLines, \.orderLines), (ChartKeys.extremes, \.extremes),
    ]
  }

  /// The kept choices; what was never chosen keeps its default.
  init(kept defaults: UserDefaults) {
    self.init()
    for item in Self.switches where defaults.object(forKey: item.key) != nil {
      self[keyPath: item.value] = defaults.bool(forKey: item.key)
    }
    if let kept = defaults.string(forKey: ChartKeys.style).flatMap(ChartKind.init(rawValue:)) { kind = kept }
  }

  func keep(in defaults: UserDefaults) {
    for item in Self.switches { defaults.set(self[keyPath: item.value], forKey: item.key) }
    defaults.set(kind.rawValue, forKey: ChartKeys.style)
  }
}
