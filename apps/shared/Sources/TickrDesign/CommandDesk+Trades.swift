import Foundation
import TickrKit

extension CommandDesk {
  /// Which trade a close card sells, as its view's identity. The bot can sell a position and buy the
  /// symbol again between two reads: the new trade gets a card of its own, so a hold repeated after
  /// the sale is another card's (`HoldGuard`) and does not sell what was just bought.
  public func tradeID(_ card: CloseCard) -> String { trades.id(card.symbol) }
<<<<<<< HEAD
=======

  /// What a close the bot took does now: the broker stop comes off before anything is sold. Before the
  /// bot names the close's step, a stop still at the broker tells it. A stop the bot watches itself is
  /// not at the broker, and a position may have none at all: then nothing has to come off first, though
  /// the bot's step until its closing order works is the same `cancelling_stop`.
  func sellingLine(_ symbol: String, _ response: StatusResponseV1?) -> LocalizedStringResource {
    let status = response?.status
    let position = status?.positions.first { $0.symbol == symbol }
    let watched = position.map { $0.stop.state == .watched || $0.stopWasWatched } ?? false
    let stopFirst = switch status?.close(of: symbol)?.step {
    case .cancellingStop: !watched && position?.stop.state != .missing
    case nil: position?.stop.state.isAtBroker == true
    default: false
    }
    return stopFirst ? CommandCardText.stopFirst : CommandCardText.selling
  }
>>>>>>> origin/main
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
