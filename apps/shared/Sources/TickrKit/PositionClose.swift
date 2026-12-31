import Foundation

// Swift mirror of `PositionCloseV1`, `CloseStep` and `PositionMismatchV1` in src/tickr/api/contract.py:
// where the close of one open position is (`StatusV1.closes`), and the positions whose broker quantity
// disagrees with the bot's records (`StatusV1.mismatches`), as GET /status serves them.

/// Where the close of one open position is.
public enum CloseStep: String, FallbackDecodable, Codable, Sendable, CaseIterable {
  /// A close was asked; its broker stop is being cancelled before the sale.
  case cancellingStop = "cancelling_stop"
  /// A closing order works.
  case selling
  /// The broker refused the closing order: the stop is placed again and the close waits.
  case refused
  /// The closing order did not fill in time; the bot waits for a look.
  case notFilled = "not_filled"
  /// Asked outside the regular session: no closing order goes now and the stop stays.
  case held
  /// The broker never confirmed that the stop is off, so no closing order goes. The stop may still
  /// protect the position or be gone: only the broker knows.
  case stopUnconfirmed = "stop_unconfirmed"

  /// A value newer than the app reads as `notFilled`: a close that is stuck and wants a look.
  public static let fallback = Self.notFilled

  /// The close stopped on its way and waits for the owner; except after `stopUnconfirmed`, the stop
  /// protects the position again.
  public var stuck: Bool { self == .refused || self == .notFilled || self == .held || self == .stopUnconfirmed }
}

/// The close of one open position while it is under way or stuck. A close that filled completely
/// removes the position; its trade is then in `StatusV1.tradesToday`.
public struct PositionCloseV1: Codable, Hashable, Sendable {
  public let symbol: String
  public let step: CloseStep
  /// Shares the trade's closing orders filled so far.
  public let soldQuantity: DecimalString
  /// When the stuck step began; nil while the close is under way.
  public let since: WireTime?

  enum CodingKeys: String, CodingKey {
    case symbol, step, since
    case soldQuantity = "sold_quantity"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    symbol = try c.decode(String.self, forKey: .symbol)
    step = try c.decode(CloseStep.self, forKey: .step)
    soldQuantity = try c.decode(DecimalString.self, forKey: .soldQuantity)
    since = try c.decodeNullable(WireTime.self, forKey: .since)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(symbol, forKey: .symbol)
    try c.encode(step, forKey: .step)
    try c.encode(soldQuantity, forKey: .soldQuantity)
    try c.encodeNullable(since, forKey: .since)
  }
}

/// An open position whose quantity at the broker disagrees with the bot's records (`StatusV1.mismatches`,
/// Swift mirror of `PositionMismatchV1`): its trade's quantity-mismatch fence is on.
public struct PositionMismatchV1: Codable, Hashable, Sendable {
  public let symbol: String
  /// Shares the bot's records hold.
  public let quantity: DecimalString
  /// Shares the broker holds; 0 means it holds none (`brokerHoldsNone`).
  public let brokerQuantity: DecimalString

  enum CodingKeys: String, CodingKey {
    case symbol, quantity
    case brokerQuantity = "broker_quantity"
  }

  /// The broker holds none of the position.
  public var brokerHoldsNone: Bool { brokerQuantity.value == 0 }
}

extension StatusV1 {
  /// The disagreement on `symbol`'s position; nil while the broker agrees with the bot's records.
  public func mismatch(of symbol: String) -> PositionMismatchV1? {
    mismatches.first { $0.symbol == symbol }
  }

  /// The close of `symbol`'s position under way or stuck; nil while none is. Also nil once the
  /// broker holds none of the position and no closing order works: the bot has nothing to sell and
  /// the close cannot go on, so the question whether it was sold by hand stands in its place.
  public func close(of symbol: String) -> PositionCloseV1? {
    closes.first { $0.symbol == symbol && ($0.step == .selling || mismatch(of: symbol)?.brokerHoldsNone != true) }
  }
}

extension PositionCloseV1 {
  /// Whether the close already sold a part of the position.
  public var partSold: Bool { soldQuantity.value > 0 }

  /// The shares the whole close sells while the position still holds `held`: the bot serves a
  /// position's quantity as bought less sold, so it falls as the close fills, and "Sold 4 of 10"
  /// needs both parts.
  public func shares(held: Decimal) -> Decimal {
    held + soldQuantity.value
  }

  /// The trades a close finished between two statuses: a position whose close was under way in
  /// `previous` and that `fresh` no longer lists, with its trade in `fresh`'s trades of the day
  /// (the newest of that symbol that `previous` did not list: an earlier trade of the symbol is not
  /// this sale). The apps say each once ("ABCD sold at 12.55 · +$2.10").
  public static func finished(previous: StatusV1?, fresh: StatusV1?) -> [Trade] {
    guard let previous, let fresh else { return [] }
    let open = Set(fresh.positions.map(\.symbol))
    return previous.closes.filter { !$0.step.stuck && !open.contains($0.symbol) }.compactMap { close in
      // By when it was opened: a listed trade's exact result and entry record still change.
      let listed = Set(previous.tradesToday.filter { $0.symbol == close.symbol }.map(\.openedAt))
      return fresh.tradesToday.filter { $0.symbol == close.symbol && !listed.contains($0.openedAt) }
        .max { $0.closedAt.date < $1.closedAt.date }
    }
  }
}
