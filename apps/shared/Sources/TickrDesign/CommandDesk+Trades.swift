import Foundation
import TickrKit

extension CommandDesk {
  /// Which trade a close card sells, as its view's identity. The bot can sell a position and buy the
  /// symbol again between two reads: the new trade gets a card of its own, so a hold repeated after
  /// the sale is another card's (`HoldGuard`) and does not sell what was just bought.
  public func tradeID(_ card: CloseCard) -> String { trades.id(card.symbol) }

  /// What a close the bot took does now: the broker stop comes off before anything is sold. A stop
  /// the bot watches itself is not at the broker, so nothing has to come off first.
  func sellingLine(_ symbol: String, _ response: StatusResponseV1?) -> LocalizedStringResource {
    let status = response?.status
    let watched = status?.positions.first { $0.symbol == symbol }?.stop.state == .watched
    let stopFirst = status?.close(of: symbol)?.step == .cancellingStop && !watched
    return stopFirst ? CommandCardText.stopFirst : CommandCardText.selling
  }
}

/// When the position in each symbol was opened, as last read. A sold one keeps its time until the
/// symbol is bought again: its card stays the same one while it shows done.
struct OpenTrades {
  private var opened: [String: Date] = [:]

  mutating func read(_ status: StatusV1) {
    for position in status.positions { opened[position.symbol] = position.openedAt.date }
  }

  func id(_ symbol: String) -> String {
    [symbol, opened[symbol].map { String($0.timeIntervalSince1970) }].compactMap { $0 }.joined(separator: "@")
  }
}
