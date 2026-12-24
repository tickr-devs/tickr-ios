import Foundation

// broker-v1 (GET /broker) and command-challenge-v1 (POST /commands/challenge): the owner's broker
// keys per environment and the one-use challenge a live-on signs (docs/api.md, "Broker" and
// "Live trading"). The key, its secret and the full account id never come over the wire.

/// The broker keys of every environment the owner has.
public struct BrokerV1: Codable, Hashable, Sendable {
  public let environments: [BrokerEnvironmentV1]
  /// The tickr.bot account this device signed in with, for the site's key page; the apps do not use it.
  public let owner: String?
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case environments, owner
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    environments = try c.decode([BrokerEnvironmentV1].self, forKey: .environments)
    owner = try c.decodeIfPresent(String.self, forKey: .owner)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(environments, forKey: .environments)
    try c.encodeNullable(owner, forKey: .owner)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}

/// One environment (config `[broker]` name): its working key, a pending change of it and, for a
/// real-money one, whether live trading can be or is turned on.
public struct BrokerEnvironmentV1: Codable, Hashable, Sendable {
  public let environment: String
  /// Whether this environment trades real money: the apps say "Live trading", else "Paper trading".
  public let realMoney: Bool
  public let active: BrokerKeyV1?
  public let change: BrokerChangeV1?
  /// Real money only (nil otherwise): the key is checked and can be turned on, and it is on.
  public let liveReady: Bool?
  public let liveOn: Bool?
  /// Real money only: where live trading stands; nil from a bot that cannot be asked to switch.
  public let liveState: LiveState?
  /// Whether changed money limits wait for the owner's confirmation.
  public let limitsToConfirm: Bool

  enum CodingKeys: String, CodingKey {
    case environment, active, change
    case realMoney = "real_money"
    case liveReady = "live_ready"
    case liveOn = "live_on"
    case liveState = "live_state"
    case limitsToConfirm = "limits_to_confirm"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    environment = try c.decode(String.self, forKey: .environment)
    realMoney = try c.decode(Bool.self, forKey: .realMoney)
    active = try c.decodeNullable(BrokerKeyV1.self, forKey: .active)
    change = try c.decodeNullable(BrokerChangeV1.self, forKey: .change)
    liveReady = try c.decodeNullable(Bool.self, forKey: .liveReady)
    liveOn = try c.decodeNullable(Bool.self, forKey: .liveOn)
    liveState = try c.decodeIfPresent(LiveState.self, forKey: .liveState)
    limitsToConfirm = try c.decodeIfPresent(Bool.self, forKey: .limitsToConfirm) ?? false
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(environment, forKey: .environment)
    try c.encode(realMoney, forKey: .realMoney)
    try c.encodeNullable(active, forKey: .active)
    try c.encodeNullable(change, forKey: .change)
    try c.encodeNullable(liveReady, forKey: .liveReady)
    try c.encodeNullable(liveOn, forKey: .liveOn)
    try c.encodeNullable(liveState, forKey: .liveState)
    try c.encode(limitsToConfirm, forKey: .limitsToConfirm)
  }
}

/// The state of the working key. A state from a newer bot reads as `other`.
public enum BrokerKeyState: String, Codable, Sendable {
  case working, checking, refused, other

  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = Self(rawValue: raw) ?? .other
  }
}

/// The working key, by its last four characters and the masked account it trades.
public struct BrokerKeyV1: Codable, Hashable, Sendable {
  public let keyLast4: String
  public let accountLabel: String
  /// Counts the key's replacements: a live-on is confirmed for one generation only.
  public let generation: Int
  public let checkedAt: WireTime?
  public let state: BrokerKeyState
  public let cause: String?
  public let causeCodes: [ReasonV1]
  /// A digest of the account, signed into a live-on's step-up (hex); nil from an older API.
  public let accountDigest: String?

  enum CodingKeys: String, CodingKey {
    case generation, state, cause
    case keyLast4 = "key_last4"
    case accountLabel = "account_label"
    case checkedAt = "checked_at"
    case causeCodes = "cause_codes"
    case accountDigest = "account_digest"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    keyLast4 = try c.decode(String.self, forKey: .keyLast4)
    accountLabel = try c.decode(String.self, forKey: .accountLabel)
    generation = try c.decode(Int.self, forKey: .generation)
    checkedAt = try c.decodeNullable(WireTime.self, forKey: .checkedAt)
    state = try c.decode(BrokerKeyState.self, forKey: .state)
    cause = try c.decodeNullable(String.self, forKey: .cause)
    causeCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .causeCodes) ?? []
    accountDigest = try c.decodeIfPresent(String.self, forKey: .accountDigest)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(keyLast4, forKey: .keyLast4)
    try c.encode(accountLabel, forKey: .accountLabel)
    try c.encode(generation, forKey: .generation)
    try c.encodeNullable(checkedAt, forKey: .checkedAt)
    try c.encode(state, forKey: .state)
    try c.encodeNullable(cause, forKey: .cause)
    try c.encode(causeCodes, forKey: .causeCodes)
    try c.encodeIfPresent(accountDigest, forKey: .accountDigest)
  }

  /// Why the key was refused, in the person's language (the bot's words for an unknown code).
  public var causeText: String? { ApiText.prose(causeCodes, text: cause) }
}

/// What a pending change does. A kind from a newer bot reads as `other`.
public enum BrokerChangeKind: String, Codable, Sendable {
  case replace
  case removeWhenFlat = "remove_when_flat"
  case removeNow = "remove_now"
  case other

  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = Self(rawValue: raw) ?? .other
  }
}

/// Where a pending change stands. A state from a newer bot reads as `other`.
public enum BrokerChangeState: String, Codable, Sendable {
  case waitingFlat = "waiting_flat"
  case restartPending = "restart_pending"
  case applying, refused, other

  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = Self(rawValue: raw) ?? .other
  }
}

/// A replacement or removal of the working key requested on tickr.bot, kept apart from
/// the working key until it applies.
public struct BrokerChangeV1: Codable, Hashable, Sendable {
  public let kind: BrokerChangeKind
  public let state: BrokerChangeState
  /// The new key and account (a replacement); nil for a removal.
  public let keyLast4: String?
  public let accountLabel: String?
  public let requestedAt: WireTime
  public let cause: String?
  public let causeCodes: [ReasonV1]

  enum CodingKeys: String, CodingKey {
    case kind, state, cause
    case keyLast4 = "key_last4"
    case accountLabel = "account_label"
    case requestedAt = "requested_at"
    case causeCodes = "cause_codes"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    kind = try c.decode(BrokerChangeKind.self, forKey: .kind)
    state = try c.decode(BrokerChangeState.self, forKey: .state)
    keyLast4 = try c.decodeNullable(String.self, forKey: .keyLast4)
    accountLabel = try c.decodeNullable(String.self, forKey: .accountLabel)
    requestedAt = try c.decode(WireTime.self, forKey: .requestedAt)
    cause = try c.decodeNullable(String.self, forKey: .cause)
    causeCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .causeCodes) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(kind, forKey: .kind)
    try c.encode(state, forKey: .state)
    try c.encodeNullable(keyLast4, forKey: .keyLast4)
    try c.encodeNullable(accountLabel, forKey: .accountLabel)
    try c.encode(requestedAt, forKey: .requestedAt)
    try c.encodeNullable(cause, forKey: .cause)
    try c.encode(causeCodes, forKey: .causeCodes)
  }

  /// Why the change was refused, in the person's language (the bot's words for an unknown code).
  public var causeText: String? { ApiText.prose(causeCodes, text: cause) }
}

/// A one-use challenge a live-on signs with the device's Face ID or Touch ID key.
public struct CommandChallengeV1: Codable, Hashable, Sendable {
  /// Base64url of random bytes, signed as part of the live-on's step-up text.
  public let challenge: String
  public let expiresAt: WireTime
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case challenge
    case expiresAt = "expires_at"
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    challenge = try c.decode(String.self, forKey: .challenge)
    expiresAt = try c.decode(WireTime.self, forKey: .expiresAt)
  }
}
