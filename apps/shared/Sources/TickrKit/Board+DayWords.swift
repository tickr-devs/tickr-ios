import Foundation

extension Board.DayParts {
  /// Both parts in words with `amount` their signed dollars, a zero one too: "Closed $0.00",
  /// "Open +$16.53".
  public func words(_ amount: (Decimal) -> String) -> [String] {
    [L10n.dayPartsClosed(amount(closed)), L10n.dayPartsOpen(amount(open))].map { String(localized: $0) }
  }
}
