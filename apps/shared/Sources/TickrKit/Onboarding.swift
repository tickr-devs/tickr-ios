import Foundation

/// GET /account/onboarding: what the signed-in tickr.bot account has seen, on any of its devices
/// and on the site. Display marks only.
public struct OnboardingV1: Codable, Hashable, Sendable {
  /// When the account finished or skipped the first-run tour; nil while it has not.
  public let tourSeenAt: WireTime?
  public let apiVersion: Int
  /// Until the bot's first start where it needs a phone for alerts; nil elsewhere.
  public let setup: BotSetupV1?

  enum CodingKeys: String, CodingKey {
    case tourSeenAt = "tour_seen_at"
    case apiVersion = "api_version"
    case setup
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    tourSeenAt = try c.decodeNullable(WireTime.self, forKey: .tourSeenAt)
    // Added after version 1 shipped: an older bot does not send it.
    setup = try c.decodeIfPresent(BotSetupV1.self, forKey: .setup)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encodeNullable(tourSeenAt, forKey: .tourSeenAt)
    try c.encode(apiVersion, forKey: .apiVersion)
    try c.encodeNullable(setup, forKey: .setup)
  }
}

/// What the bot itself knows of a new user's setup; its broker key is in `BrokerV1`.
public struct BotSetupV1: Codable, Hashable, Sendable {
  /// Whether a signed-in iPhone or iPad is registered for alerts, which the start needs; nil when
  /// the bot cannot read the registrations.
  public let alertPhone: Bool?

  enum CodingKeys: String, CodingKey {
    case alertPhone = "alert_phone"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    alertPhone = try c.decodeNullable(Bool.self, forKey: .alertPhone)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encodeNullable(alertPhone, forKey: .alertPhone)
  }
}
