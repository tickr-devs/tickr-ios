import Foundation

// Swift mirror of GET /backtest/run and GET /backtest/trades: what one set of rules did over a range
// of past days. Simulated.

/// Simulated totals. `slippageUsd` is already taken from `netUsd`; spread and fees are not counted.
/// `gainedUsd` and `lostUsd` are both zero or above.
public struct BacktestSummaryV1: Codable, Hashable, Sendable {
  public let days: Int
  public let daysInPlus: Int
  public let buys: Int
  public let won: Int
  public let netUsd: DecimalString
  public let gainedUsd: DecimalString
  public let lostUsd: DecimalString
  public let slippageUsd: DecimalString
  public let deepestFallUsd: DecimalString
  /// Without the `bestLeftOut` best trades.
  public let withoutBestUsd: DecimalString
  public let bestLeftOut: Int

  enum CodingKeys: String, CodingKey {
    case days, buys, won
    case daysInPlus = "days_in_plus"
    case netUsd = "net_usd"
    case gainedUsd = "gained_usd"
    case lostUsd = "lost_usd"
    case slippageUsd = "slippage_usd"
    case deepestFallUsd = "deepest_fall_usd"
    case withoutBestUsd = "without_best_usd"
    case bestLeftOut = "best_left_out"
  }
}

/// One day of a run.
public struct BacktestRunDayV1: Codable, Hashable, Sendable {
  public let day: WireDate
  public let buys: Int
  public let netUsd: DecimalString

  enum CodingKeys: String, CodingKey {
    case day, buys
    case netUsd = "net_usd"
  }
}

/// The trades one exit rule closed.
public struct BacktestExitTotalV1: Codable, Hashable, Sendable {
  public let exit: BacktestExit
  public let trades: Int
  public let netUsd: DecimalString

  enum CodingKeys: String, CodingKey {
    case exit, trades
    case netUsd = "net_usd"
  }
}

/// The running total after one trade, or at the end of a day.
public struct BacktestPointV1: Codable, Hashable, Sendable {
  public let at: WireTime
  public let totalUsd: DecimalString

  enum CodingKeys: String, CodingKey {
    case at
    case totalUsd = "total_usd"
  }
}

/// POST and GET /backtest/run: one set of rules over a range of days. `key` names the rules in
/// the other routes. While `state` is not done, everything below `cause` covers the days counted so
/// far.
public struct BacktestRunV1: Codable, Hashable, Sendable {
  public let key: String
  /// Nil when one is newer than the app.
  public let rules: [BacktestRuleV1]?
  public let firstDay: WireDate
  public let lastDay: WireDate
  public let state: BacktestRunState
  public let daysTotal: Int
  public let daysDone: Int
  public let availableAt: WireTime?
  public let cause: String?
  public let summary: BacktestSummaryV1
  public let days: [BacktestRunDayV1]
  public let exits: [BacktestExitTotalV1]
  /// Result of the trades in stocks that closed the day higher.
  public let closedUpUsd: DecimalString
  public let closedDownUsd: DecimalString
  public let curve: [BacktestPointV1]
  public let apiVersion: Int
  public let causeCodes: [ReasonV1]

  enum CodingKeys: String, CodingKey {
    case key, rules, state, cause, summary, days, exits, curve
    case firstDay = "first_day"
    case lastDay = "last_day"
    case daysTotal = "days_total"
    case daysDone = "days_done"
    case availableAt = "available_at"
    case closedUpUsd = "closed_up_usd"
    case closedDownUsd = "closed_down_usd"
    case apiVersion = "api_version"
    case causeCodes = "cause_codes"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    key = try c.decode(String.self, forKey: .key)
    rules = try c.decodeKnown([BacktestRuleV1].self, forKey: .rules)
    firstDay = try c.decode(WireDate.self, forKey: .firstDay)
    lastDay = try c.decode(WireDate.self, forKey: .lastDay)
    state = try c.decode(BacktestRunState.self, forKey: .state)
    daysTotal = try c.decode(Int.self, forKey: .daysTotal)
    daysDone = try c.decode(Int.self, forKey: .daysDone)
    availableAt = try c.decodeNullable(WireTime.self, forKey: .availableAt)
    cause = try c.decodeNullable(String.self, forKey: .cause)
    summary = try c.decode(BacktestSummaryV1.self, forKey: .summary)
    days = try c.decode([BacktestRunDayV1].self, forKey: .days)
    exits = try c.decode([BacktestExitTotalV1].self, forKey: .exits)
    closedUpUsd = try c.decode(DecimalString.self, forKey: .closedUpUsd)
    closedDownUsd = try c.decode(DecimalString.self, forKey: .closedDownUsd)
    curve = try c.decode([BacktestPointV1].self, forKey: .curve)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    causeCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .causeCodes) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(key, forKey: .key)
    try c.encodeNullable(rules, forKey: .rules)
    try c.encode(firstDay, forKey: .firstDay)
    try c.encode(lastDay, forKey: .lastDay)
    try c.encode(state, forKey: .state)
    try c.encode(daysTotal, forKey: .daysTotal)
    try c.encode(daysDone, forKey: .daysDone)
    try c.encodeNullable(availableAt, forKey: .availableAt)
    try c.encodeNullable(cause, forKey: .cause)
    try c.encode(summary, forKey: .summary)
    try c.encode(days, forKey: .days)
    try c.encode(exits, forKey: .exits)
    try c.encode(closedUpUsd, forKey: .closedUpUsd)
    try c.encode(closedDownUsd, forKey: .closedDownUsd)
    try c.encode(curve, forKey: .curve)
    try c.encode(apiVersion, forKey: .apiVersion)
    try c.encode(causeCodes, forKey: .causeCodes)
  }
}

/// The stop price from a moment on.
public struct BacktestStopV1: Codable, Hashable, Sendable {
  public let since: WireTime
  public let price: DecimalString
}

/// One simulated trade. `signalAt`: the minute on which all entry rules held; the buy is at the
/// stock's next trade.
public struct BacktestTradeV1: Codable, Hashable, Sendable {
  public let day: WireDate
  public let symbol: String
  public let signalAt: WireTime
  public let boughtAt: WireTime
  public let buyPrice: DecimalString
  public let shares: Int
  public let soldAt: WireTime
  public let sellPrice: DecimalString
  public let exit: BacktestExit
  public let netUsd: DecimalString
  public let slippageUsd: DecimalString
  /// The stock's day.
  public let changePercent: DecimalString
  /// From the buy until everything is sold, sold before or not.
  public let highestPrice: DecimalString
  /// The stop price by change, for the chart; empty in lists of several days.
  public let stops: [BacktestStopV1]

  enum CodingKeys: String, CodingKey {
    case day, symbol, shares, exit, stops
    case signalAt = "signal_at"
    case boughtAt = "bought_at"
    case buyPrice = "buy_price"
    case soldAt = "sold_at"
    case sellPrice = "sell_price"
    case netUsd = "net_usd"
    case slippageUsd = "slippage_usd"
    case changePercent = "change_percent"
    case highestPrice = "highest_price"
  }
}

/// GET /backtest/trades: the first of the `total` trades in the asked order.
public struct BacktestTradesV1: Codable, Hashable, Sendable {
  public let key: String
  public let firstDay: WireDate
  public let lastDay: WireDate
  public let order: BacktestOrder
  public let total: Int
  public let trades: [BacktestTradeV1]
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case key, order, total, trades
    case firstDay = "first_day"
    case lastDay = "last_day"
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    key = try c.decode(String.self, forKey: .key)
    firstDay = try c.decode(WireDate.self, forKey: .firstDay)
    lastDay = try c.decode(WireDate.self, forKey: .lastDay)
    order = try c.decode(BacktestOrder.self, forKey: .order)
    total = try c.decode(Int.self, forKey: .total)
    trades = try c.decode([BacktestTradeV1].self, forKey: .trades)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(key, forKey: .key)
    try c.encode(firstDay, forKey: .firstDay)
    try c.encode(lastDay, forKey: .lastDay)
    try c.encode(order, forKey: .order)
    try c.encode(total, forKey: .total)
    try c.encode(trades, forKey: .trades)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}
