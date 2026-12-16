import Foundation

// broker-accounts-v1 (GET /broker-accounts): the accounts the bot's broker key lists and which one
// it trades (docs/api.md, "Broker account"). An account is named by its handle, a keyed digest the
// bot makes; the account id and its full number never come over the wire.

/// Why the operator cannot choose another account now. A value from a newer bot reads as `other`.
public enum AccountSwitchBlock: String, FallbackDecodable {
  case tradesOpen = "trades_open"
  case authorizedEnvironment = "authorized_environment"
  case listNotRead = "list_not_read"
  case stopping
  case other

  /// A value newer than the app reads as `other`.
  public static let fallback = Self.other
}

/// One listed account.
public struct BrokerAccountV1: Codable, Hashable, Sendable, Identifiable {
  /// What a choose-account names; never the account id.
  public let handle: String
  /// The broker's name for the account kind ("Individual Margin"), shown as it comes.
  public let label: String
  /// The last four characters of the account number; nil when the broker sends none.
  public let numberLast4: String?
  /// Whether the bot can trade this kind of account (a margin account only).
  public let tradable: Bool
  /// The account the running bot trades.
  public let inUse: Bool
  /// The account the operator chose; it differs from `inUse` while the bot restarts on it.
  public let chosen: Bool

  public var id: String { handle }

  enum CodingKeys: String, CodingKey {
    case handle, label, tradable, chosen
    case numberLast4 = "number_last4"
    case inUse = "in_use"
  }

  public init(handle: String, label: String, numberLast4: String?, tradable: Bool, inUse: Bool, chosen: Bool) {
    self.handle = handle
    self.label = label
    self.numberLast4 = numberLast4
    self.tradable = tradable
    self.inUse = inUse
    self.chosen = chosen
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    handle = try c.decode(String.self, forKey: .handle)
    label = try c.decode(String.self, forKey: .label)
    numberLast4 = try c.decodeNullable(String.self, forKey: .numberLast4)
    tradable = try c.decode(Bool.self, forKey: .tradable)
    inUse = try c.decode(Bool.self, forKey: .inUse)
    chosen = try c.decode(Bool.self, forKey: .chosen)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(handle, forKey: .handle)
    try c.encode(label, forKey: .label)
    try c.encodeNullable(numberLast4, forKey: .numberLast4)
    try c.encode(tradable, forKey: .tradable)
    try c.encode(inUse, forKey: .inUse)
    try c.encode(chosen, forKey: .chosen)
  }
}

/// The key's accounts as the bot last read them.
public struct BrokerAccountsV1: Codable, Hashable, Sendable {
  public let writtenAt: WireTime
  /// When the list was last read; nil until a read succeeds. The age of the list.
  public let readAt: WireTime?
  public let accounts: [BrokerAccountV1]
  /// The chosen account is not listed: the bot takes no new entry until another one is chosen.
  public let chosenMissing: Bool
  /// Why a choice is refused now; nil when one can be made.
  public let switchBlocked: AccountSwitchBlock?
  /// The bot's own words for `switchBlocked`, for logs only: the apps show the code's text.
  public let switchBlockedCause: String?
  public let schemaVersion: Int

  enum CodingKeys: String, CodingKey {
    case accounts
    case writtenAt = "written_at"
    case readAt = "read_at"
    case chosenMissing = "chosen_missing"
    case switchBlocked = "switch_blocked"
    case switchBlockedCause = "switch_blocked_cause"
    case schemaVersion = "schema_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    schemaVersion = try c.decodeVersion(forKey: .schemaVersion, expected: Wire.brokerAccountsSchemaVersion)
    writtenAt = try c.decode(WireTime.self, forKey: .writtenAt)
    readAt = try c.decodeNullable(WireTime.self, forKey: .readAt)
    accounts = try c.decode([BrokerAccountV1].self, forKey: .accounts)
    chosenMissing = try c.decode(Bool.self, forKey: .chosenMissing)
    switchBlocked = try c.decodeNullable(AccountSwitchBlock.self, forKey: .switchBlocked)
    switchBlockedCause = try c.decodeNullable(String.self, forKey: .switchBlockedCause)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(writtenAt, forKey: .writtenAt)
    try c.encodeNullable(readAt, forKey: .readAt)
    try c.encode(accounts, forKey: .accounts)
    try c.encode(chosenMissing, forKey: .chosenMissing)
    try c.encodeNullable(switchBlocked, forKey: .switchBlocked)
    try c.encodeNullable(switchBlockedCause, forKey: .switchBlockedCause)
    try c.encode(schemaVersion, forKey: .schemaVersion)
  }
}
