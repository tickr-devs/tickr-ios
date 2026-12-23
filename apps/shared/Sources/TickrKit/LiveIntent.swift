import Foundation

// live-intent-v1: what the owner confirms when live trading is turned on, or its changed limits
// (docs/api.md in the bot's repository).

/// Live trading of one environment. A state from a newer bot reads as `other`.
public enum LiveState: String, Codable, Sendable {
  case off
  /// Turned on; the bot moves there once no paper trade is open.
  case starting
  case on
  /// Buys nothing until the changed money limits are confirmed.
  case limitsChanged = "limits_changed"
  /// Buys nothing; open trades end by the normal rules.
  case turningOff = "turning_off"
  case other

  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = Self(rawValue: raw) ?? .other
  }
}

/// What a live trading confirmation is for. A purpose from a newer bot reads as `other`, which
/// this app never signs.
public enum LiveConfirms: String, Codable, Sendable {
  case liveOn = "live_on"
  /// Changed limits, which stopped new trades.
  case limits
  /// The next trading day's limits, while live trading is on.
  case nextLimits = "next_limits"
  case other

  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = Self(rawValue: raw) ?? .other
  }
}

/// The money limits a confirmation covers.
public struct LiveLimitsV1: Codable, Hashable, Sendable {
  public let maxDailyLossUsd: DecimalString
  public let positionNotionalCapUsd: DecimalString
  public let maxOpenPositions: Int

  enum CodingKeys: String, CodingKey {
    case maxDailyLossUsd = "max_daily_loss_usd"
    case positionNotionalCapUsd = "position_notional_cap_usd"
    case maxOpenPositions = "max_open_positions"
  }
}

/// POST /live-trading/intent: what the owner is about to confirm.
public struct LiveIntentV1: Codable, Hashable, Sendable {
  public let environment: String
  public let intentID: String
  public let confirms: LiveConfirms
  /// Signed as it is, byte for byte.
  public let message: String
  public let limits: LiveLimitsV1
  /// The next trading day's, when a saved change waits for it.
  public let nextLimits: LiveLimitsV1?
  /// When that day starts, if the bot knows.
  public let nextFrom: WireTime?
  /// Settings keys of the money limits that differ from the confirmed ones; empty when the bot
  /// does not know them.
  public let changed: [String]
  public let expiresAt: WireTime
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case environment, confirms, message, limits, changed
    case intentID = "intent_id"
    case nextLimits = "next_limits"
    case nextFrom = "next_from"
    case expiresAt = "expires_at"
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    environment = try c.decode(String.self, forKey: .environment)
    intentID = try c.decode(String.self, forKey: .intentID)
    confirms = try c.decode(LiveConfirms.self, forKey: .confirms)
    message = try c.decode(String.self, forKey: .message)
    limits = try c.decode(LiveLimitsV1.self, forKey: .limits)
    nextLimits = try c.decodeNullable(LiveLimitsV1.self, forKey: .nextLimits)
    nextFrom = try c.decodeNullable(WireTime.self, forKey: .nextFrom)
    changed = try c.decode([String].self, forKey: .changed)
    expiresAt = try c.decode(WireTime.self, forKey: .expiresAt)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(environment, forKey: .environment)
    try c.encode(intentID, forKey: .intentID)
    try c.encode(confirms, forKey: .confirms)
    try c.encode(message, forKey: .message)
    try c.encode(limits, forKey: .limits)
    try c.encodeNullable(nextLimits, forKey: .nextLimits)
    try c.encodeNullable(nextFrom, forKey: .nextFrom)
    try c.encode(changed, forKey: .changed)
    try c.encode(expiresAt, forKey: .expiresAt)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}
