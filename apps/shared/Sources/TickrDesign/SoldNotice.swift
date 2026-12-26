import Foundation
import TickrKit

extension CloseStepText {
  /// The notice once a close sold everything, both apps' own: its result never breaks across lines,
  /// so no "+" is left at a line's end. `pastDay`: a past day is on screen, so it says the sale is today's.
  public static func soldNotice(
    _ symbol: String, at price: Decimal, result: Decimal, pastDay: Bool
  ) -> LocalizedStringResource {
    soldNotice(symbol, Money.price(price), Money.unbroken(Money.signedUSD(result)), pastDay: pastDay)
  }
}
