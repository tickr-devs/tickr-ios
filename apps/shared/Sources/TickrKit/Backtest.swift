import Foundation

// Swift mirror of the backtest in src/tickr/api/contract.py (GET /backtest and the
// routes below it): what a set of rules would have bought and sold on past days of the whole
// market. Calculated on past days, and apart from the bot: nothing here is the bot's own trading.

/// What a rule is for. All entry rules that are on must hold on one finished minute; the first exit
/// rule that comes true sells.
public enum BacktestRuleGroup: String, KnownDecodable, CaseIterable {
  case entry, exit, money
}

/// How a rule's value reads: a number, a New York time, or only on and off.
public enum BacktestUnit: String, KnownDecodable {
  case usd, percent, times, minutes, count, time, flag
}

/// How far a run is: days are missing and nothing calculates them, calculating, every day has a
/// result, or ended with a cause.
public enum BacktestRunState: String, FallbackDecodable {
  case idle, running, done, failed

  /// A value newer than the app reads as `failed`.
  public static let fallback = Self.failed
}

/// Which rule sold.
public enum BacktestExit: String, FallbackDecodable {
  case stop, trail, target
  case belowVwap = "below_vwap"
  case trendDown = "trend_down"
  case afterMinutes = "after_minutes"
  case flatTime = "flat_time"
  /// The stock did not trade again that day.
  case lastTrade = "last_trade"
  case other

  /// A rule newer than the app.
  public static let fallback = Self.other
}

/// Why a buy did not happen although every entry rule held.
public enum BacktestRefusal: String, FallbackDecodable {
  case positions
  case dayLoss = "day_loss"
  /// One share costs more than the money for one position.
  case size
  case cash
  /// Too little volume for one share.
  case thin
  /// No trade soon after the signal.
  case late
  case other

  /// A cause newer than the app.
  public static let fallback = Self.other
}

/// The order of a list of trades.
public enum BacktestOrder: String, FallbackDecodable {
  case time, best, worst

  public static let fallback = Self.time
}

/// One rule that is on. `value` in the unit of its limit: a number in plain digits, a New York time
/// "HH:MM", or "true".
public struct BacktestRuleV1: Codable, Hashable, Sendable {
  public let group: BacktestRuleGroup
  public let rule: String
  public let value: String

  public init(group: BacktestRuleGroup, rule: String, value: String) {
    self.group = group
    self.rule = rule
    self.value = value
  }
}

/// What one rule accepts, in the order the apps list them. `low`, `high` and `start` (the value it
/// gets when switched on) are written like `BacktestRuleV1.value`, `step` is a number (minutes
/// for a time); all four are nil for a flag.
public struct BacktestLimitV1: Codable, Hashable, Sendable {
  public let group: BacktestRuleGroup
  public let rule: String
  public let unit: BacktestUnit
  /// Whether the rule can be off.
  public let optional: Bool
  public let low: String?
  public let high: String?
  public let step: String?
  public let start: String?

  enum CodingKeys: String, CodingKey {
    case group, rule, unit, optional, low, high, step, start
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    group = try c.decode(BacktestRuleGroup.self, forKey: .group)
    rule = try c.decode(String.self, forKey: .rule)
    unit = try c.decode(BacktestUnit.self, forKey: .unit)
    optional = try c.decode(Bool.self, forKey: .optional)
    low = try c.decodeNullable(String.self, forKey: .low)
    high = try c.decodeNullable(String.self, forKey: .high)
    step = try c.decodeNullable(String.self, forKey: .step)
    start = try c.decodeNullable(String.self, forKey: .start)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(group, forKey: .group)
    try c.encode(rule, forKey: .rule)
    try c.encode(unit, forKey: .unit)
    try c.encode(optional, forKey: .optional)
    try c.encodeNullable(low, forKey: .low)
    try c.encodeNullable(high, forKey: .high)
    try c.encodeNullable(step, forKey: .step)
    try c.encodeNullable(start, forKey: .start)
  }
}

/// A set of rules. A built-in one never changes.
public struct BacktestSetV1: Codable, Hashable, Sendable {
  public let id: String
  public let title: String
  public let about: String
  public let builtIn: Bool
  public let fromAi: Bool
  public let savedAt: WireTime?
  /// Nil when it no longer fits the limits or has a rule newer than the app: it can be deleted, not
  /// run.
  public let rules: [BacktestRuleV1]?

  enum CodingKeys: String, CodingKey {
    case id, title, about, rules
    case builtIn = "built_in"
    case fromAi = "from_ai"
    case savedAt = "saved_at"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    title = try c.decode(String.self, forKey: .title)
    about = try c.decode(String.self, forKey: .about)
    builtIn = try c.decode(Bool.self, forKey: .builtIn)
    fromAi = try c.decode(Bool.self, forKey: .fromAi)
    savedAt = try c.decodeNullable(WireTime.self, forKey: .savedAt)
    rules = try c.decodeKnown([BacktestRuleV1].self, forKey: .rules)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encode(title, forKey: .title)
    try c.encode(about, forKey: .about)
    try c.encode(builtIn, forKey: .builtIn)
    try c.encode(fromAi, forKey: .fromAi)
    try c.encodeNullable(savedAt, forKey: .savedAt)
    try c.encodeNullable(rules, forKey: .rules)
  }
}

/// A past session of the whole market.
public struct BacktestHistoryDayV1: Codable, Hashable, Sendable {
  public let day: WireDate
  public let rose: Int
  public let fell: Int
  /// How many of it the backtest holds.
  public let stocks: Int
}

/// GET /backtest: what can be backtested.
public struct BacktestV1: Codable, Hashable, Sendable {
  /// Oldest first; empty: no history on this server.
  public let days: [BacktestHistoryDayV1]
  /// Without the rules newer than the app.
  public let limits: [BacktestLimitV1]
  /// Built-in first, then saved, oldest first.
  public let sets: [BacktestSetV1]
  /// While the bot's trading day refuses a new calculation, its extended close.
  public let availableAt: WireTime?
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case days, limits, sets
    case availableAt = "available_at"
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    days = try c.decode([BacktestHistoryDayV1].self, forKey: .days)
    limits = try c.decodeEachKnown(BacktestLimitV1.self, forKey: .limits)
    sets = try c.decode([BacktestSetV1].self, forKey: .sets)
    availableAt = try c.decodeNullable(WireTime.self, forKey: .availableAt)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(days, forKey: .days)
    try c.encode(limits, forKey: .limits)
    try c.encode(sets, forKey: .sets)
    try c.encodeNullable(availableAt, forKey: .availableAt)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}
