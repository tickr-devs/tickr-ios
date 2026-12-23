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
  /// the strategy's `next` ENTER; nil while none filled.
  static func price(decided: Date, next: Date?, in fills: [EntryFill]) -> Double? {
    fills.filter { $0.at >= decided && $0.at < (next ?? .distantFuture) }
      .min { $0.at < $1.at }?.price
  }

  /// The fill price of the ENTER at `index` of `decisions` (oldest first).
  public static func price(ofEnterAt index: Int, in decisions: [DecisionV1], fills: [EntryFill]) -> Double? {
    let next = decisions[decisions.index(after: index)...].first { !$0.observer && $0.action == .enter }
    return price(decided: decisions[index].at.date, next: next?.at.date, in: fills)
  }
}
