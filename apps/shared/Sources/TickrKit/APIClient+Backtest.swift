import Foundation

// The backtest (GET /backtest and the routes below it, docs/api.md "Backtest of rules"): what the
// Backtest screens read and ask for. Nothing here reaches the bot's trading.
extension APIClient {
  /// API paths of the backtest.
  static let backtestPath = "/backtest"
  static let backtestRunPath = "/backtest/run"
  static let backtestTradesPath = "/backtest/trades"
  static let backtestDayPath = "/backtest/day"
  static let backtestStockPath = "/backtest/stock"
  static let backtestSetsPath = "/backtest/sets"
  /// Query items and body keys; the days and the symbol are named as in the bot's other routes.
  static let backtestKeyField = "key"
  static let backtestOrderField = "order"
  static let backtestLimitField = "limit"
  static let backtestDayField = "day"
  static let backtestIdField = "id"
  static let backtestRulesField = "rules"
  static let backtestGroupField = "group"
  static let backtestRuleField = "rule"
  static let backtestValueField = "value"
  static let backtestTitleField = "title"
  static let backtestAboutField = "about"
  static let backtestFromAiField = "from_ai"
  static let backtestSavedAtField = "saved_at"

  /// The past days there are, every rule with its limits, and the sets of rules.
  public func backtest() async throws -> BacktestV1 {
    try await perform(request(path: Self.backtestPath, body: nil), expect: Self.ok)
  }

  /// Simulate `rules` from `first` to `last`, both included. Accepted (202) answers the run as it
  /// now stands, with the results kept from before; the days left are calculated on the server.
  public func startBacktest(
    _ rules: [BacktestRuleV1], from first: WireDate, to last: WireDate
  ) async throws -> BacktestRunV1 {
    let body = try Self.body([Self.backtestRulesField: Self.wire(rules), Self.fromQuery: first.text,
      Self.toQuery: last.text])
    return try await perform(request(path: Self.backtestRunPath, body: body), expect: Self.accepted)
  }

  /// The run of the rules named by `key`, as it now stands.
  public func backtestRun(key: String, from first: WireDate, to last: WireDate) async throws -> BacktestRunV1 {
    try await perform(request(path: Self.backtestRunPath, query: Self.range(key, first, last), body: nil),
      expect: Self.ok)
  }

  /// End that run's calculation; its finished days stay.
  public func cancelBacktest(key: String, from first: WireDate, to last: WireDate) async throws -> BacktestRunV1 {
    try await perform(request(path: Self.backtestRunPath, query: Self.range(key, first, last),
      method: Self.delete, body: nil), expect: Self.ok)
  }

  /// The run's trades in `order`, at most `limit` of them.
  public func backtestTrades(
    key: String, from first: WireDate, to last: WireDate, order: BacktestOrder, limit: Int
  ) async throws -> BacktestTradesV1 {
    let query = Self.range(key, first, last)
      + [(Self.backtestOrderField, order.rawValue), (Self.backtestLimitField, String(limit))]
    return try await perform(request(path: Self.backtestTradesPath, query: query, body: nil), expect: Self.ok)
  }

  /// The gainers and losers of `day`, with what the rules named by `key` did.
  public func backtestDay(_ day: WireDate, key: String?) async throws -> BacktestDayV1 {
    try await perform(request(path: Self.backtestDayPath, query: Self.day(day, key: key), body: nil),
      expect: Self.ok)
  }

  /// One stock's `day` for the chart, with the trades and the signals of the rules named by `key`.
  public func backtestStock(_ symbol: String, day: WireDate, key: String?) async throws -> BacktestStockV1 {
    try await perform(request(path: Self.backtestStockPath,
      query: [(Self.symbolQuery, symbol)] + Self.day(day, key: key), body: nil), expect: Self.ok)
  }

  /// Save `set` as a new set of rules, or over the saved one it came from. The bot refuses a set
  /// another device changed since (409 `conflict`).
  public func saveBacktestSet(_ set: BacktestSetDraft) async throws -> BacktestV1 {
    var fields: [String: Any] = [Self.backtestTitleField: set.title, Self.backtestAboutField: set.about,
      Self.backtestFromAiField: set.fromAi, Self.backtestRulesField: Self.wire(set.rules)]
    if let replaced = set.replaces {
      fields[Self.backtestIdField] = replaced.id
      fields[Self.backtestSavedAtField] = replaced.savedAt.text
    }
    return try await perform(request(path: Self.backtestSetsPath, body: Self.body(fields)), expect: Self.ok)
  }

  /// Delete the saved set `id`.
  public func deleteBacktestSet(id: String) async throws -> BacktestV1 {
    try await perform(request(path: Self.backtestSetsPath, query: [(Self.backtestIdField, id)],
      method: Self.delete, body: nil), expect: Self.ok)
  }

  private static func body(_ fields: [String: Any]) throws -> Data {
    try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
  }

  private static func wire(_ rules: [BacktestRuleV1]) -> [[String: String]] {
    rules.map {
      [backtestGroupField: $0.group.rawValue, backtestRuleField: $0.rule, backtestValueField: $0.value]
    }
  }

  private static func range(_ key: String, _ first: WireDate, _ last: WireDate) -> [(String, String)] {
    [(backtestKeyField, key), (fromQuery, first.text), (toQuery, last.text)]
  }

  private static func day(_ day: WireDate, key: String?) -> [(String, String)] {
    [(backtestDayField, day.text)] + (key.map { [(backtestKeyField, $0)] } ?? [])
  }
}

/// A set of rules to save.
public struct BacktestSetDraft: Hashable, Sendable {
  /// The saved set a draft is written over, and when this device saw it saved.
  public struct Replaced: Hashable, Sendable {
    public let id: String
    public let savedAt: WireTime

    public init(id: String, savedAt: WireTime) {
      self.id = id
      self.savedAt = savedAt
    }
  }

  public let title: String
  public let about: String
  public let fromAi: Bool
  public let rules: [BacktestRuleV1]
  /// Nil for a new set.
  public let replaces: Replaced?

  public init(title: String, about: String, fromAi: Bool, rules: [BacktestRuleV1], replaces: Replaced? = nil) {
    self.title = title
    self.about = about
    self.fromAi = fromAi
    self.rules = rules
    self.replaces = replaces
  }
}
