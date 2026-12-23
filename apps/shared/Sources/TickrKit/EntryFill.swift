import Foundation

/// When and at what price the bot bought a charted symbol: where the chart marks the ENTER that led
/// to it. A decision carries no price of its own once it was taken, and the close of its candle
/// moves while the candle forms.
public struct EntryFill: Hashable, Sendable {
  public let at: Date
  public let price: Double

  public init(at: Date, price: Decimal) {
    self.at = at
    self.price = NSDecimalNumber(decimal: price).doubleValue
  }

  /// The entries of a symbol's closed trades and of its open position.
  public static func all(trades: [DayTrade], position: Position?) -> [EntryFill] {
    trades.map { EntryFill(at: $0.openedAt.date, price: $0.entryPrice.value) }
      + (position.map { [EntryFill(at: $0.openedAt.date, price: $0.entryPrice.value)] } ?? [])
  }

  /// The price an ENTER decided at `decided` was filled at: the first entry from then on, before
  /// the strategy's `next` taken ENTER; nil while none filled.
  static func price(decided: Date, next: Date?, in fills: [EntryFill]) -> Double? {
    fills.filter { $0.at >= decided && $0.at < (next ?? .distantFuture) }
      .min { $0.at < $1.at }?.price
  }

  /// The fill price of the ENTER at `index` of `decisions` (oldest first); nil unless the bot took
  /// it. A refused ENTER, or a shadow strategy's, sends no order, so it neither has a fill nor ends
  /// the wait for the fill of the one before it.
  public static func price(ofEnterAt index: Int, in decisions: [DecisionV1], fills: [EntryFill]) -> Double? {
    guard isTaken(decisions[index]) else { return nil }
    let next = decisions[decisions.index(after: index)...].first(where: isTaken)
    return price(decided: decisions[index].at.date, next: next?.at.date, in: fills)
  }

  private static func isTaken(_ decision: DecisionV1) -> Bool {
    !decision.observer && decision.action == .enter && decision.admission == .taken
  }
}
