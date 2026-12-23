import Foundation

/// The money limits the bot holds itself to right now, after its percent settings were applied to
/// the account's equity. The bot computes them; an app only shows them.
public struct AccountLimitsV1: Codable, Hashable, Sendable {
  /// The planned loss of one entry.
  public let plannedLossUsd: DecimalString
  /// The largest value of one position.
  public let positionNotionalCapUsd: DecimalString
  /// The loss that ends the day's entries.
  public let maxDailyLossUsd: DecimalString

  enum CodingKeys: String, CodingKey {
    case plannedLossUsd = "planned_loss_usd"
    case positionNotionalCapUsd = "position_notional_cap_usd"
    case maxDailyLossUsd = "max_daily_loss_usd"
  }
}

/// What the account document says of the limits in force. A bot older than the percent settings
/// sends no field at all, which an app must tell apart from a limit the bot cannot compute yet.
public enum AccountLimitsInForce: Hashable, Sendable {
  /// The bot has no percent settings.
  case unsupported
  /// The bot cannot say the amounts yet: a percent is set and no equity has been read.
  case unknown
  case known(AccountLimitsV1)
}

extension KeyedDecodingContainer {
  func decodeLimitsInForce(forKey key: Key) throws -> AccountLimitsInForce {
    guard contains(key) else { return .unsupported }
    return try decodeNullable(AccountLimitsV1.self, forKey: key).map(AccountLimitsInForce.known) ?? .unknown
  }
}

extension KeyedEncodingContainer {
  mutating func encodeLimitsInForce(_ limits: AccountLimitsInForce, forKey key: Key) throws {
    switch limits {
    case .unsupported: break
    case .unknown: try encodeNil(forKey: key)
    case .known(let amounts): try encode(amounts, forKey: key)
    }
  }
}
