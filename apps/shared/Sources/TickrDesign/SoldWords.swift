import Foundation
import TickrKit

/// What the notice of the sales `trades` says: one sale with its price and result; of several their
/// number and the sum, with each one's result under it.
public struct SoldWords: Sendable {
  public let title: LocalizedStringResource
  public let detail: String?

  /// Between two sales of `detail`.
  static let separator = " · "
  /// Between a symbol and its result.
  static let gap = " "

  /// Nil without a sale. `pastDay`: a past day is on screen, so the title says that the sale is today's.
  public init?(_ trades: [Trade], pastDay: Bool) {
    guard let first = trades.first else { return nil }
    if trades.dropFirst().isEmpty {
      title = CloseStepText.soldNotice(first.symbol, Money.price(first.exitPrice.value),
        Self.result(first.resultGrossUsd.value), pastDay: pastDay)
      detail = nil
    } else {
      let sum = trades.reduce(Decimal(0)) { $0 + $1.resultGrossUsd.value }
      title = CloseStepText.soldTogether(trades.count, Self.result(sum), pastDay: pastDay)
      detail = trades.map { sale in
        [sale.symbol, Self.result(sale.resultGrossUsd.value)].joined(separator: Self.gap)
      }
      .joined(separator: Self.separator)
    }
  }

  /// "+$47.75". Where the words wrap, a break falls before a result, never inside it.
  private static func result(_ usd: Decimal) -> String { Money.unbroken(Money.signedUSD(usd)) }
}
