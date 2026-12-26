import Foundation

extension DayV1 {
  /// The versions that opened the day's trades, each name and version once, in the order their last
  /// trades closed; none when that was not recorded.
  public var strategies: [StrategyId] {
    var found: [StrategyId] = []
    for strategy in trades.sorted(by: { $0.closedAt.date < $1.closedAt.date }).compactMap(\.strategy) {
      found.removeAll { $0.name == strategy.name && $0.version == strategy.version }
      found.append(strategy)
    }
    return found
  }
}
