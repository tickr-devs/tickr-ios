import Foundation

// Swift mirror of GET /backtest/day and GET /backtest/stock: one past day of the backtest and
// one of its stocks.

/// Where a trade was bought and sold: places in the stock's `line`.
public struct BacktestMarkV1: Codable, Hashable, Sendable {
  public let bought: Int
  public let sold: Int
}

/// One stock of a day. `line`: evenly spaced closes of the whole day; `marks`: its trades on that line.
public struct BacktestStockRowV1: Codable, Hashable, Sendable {
  public let symbol: String
  public let changePercent: DecimalString
  public let close: DecimalString
  public let line: [DecimalString]
  public let marks: [BacktestMarkV1]
  public let buys: Int
  /// The result of its trades; nil without one.
  public let netUsd: DecimalString?
  /// Why a signalled buy did not happen.
  public let refusal: BacktestRefusal?

  enum CodingKeys: String, CodingKey {
    case symbol, close, line, marks, buys, refusal
    case changePercent = "change_percent"
    case netUsd = "net_usd"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    symbol = try c.decode(String.self, forKey: .symbol)
    changePercent = try c.decode(DecimalString.self, forKey: .changePercent)
    close = try c.decode(DecimalString.self, forKey: .close)
    line = try c.decode([DecimalString].self, forKey: .line)
    marks = try c.decode([BacktestMarkV1].self, forKey: .marks)
    buys = try c.decode(Int.self, forKey: .buys)
    netUsd = try c.decodeNullable(DecimalString.self, forKey: .netUsd)
    refusal = try c.decodeNullable(BacktestRefusal.self, forKey: .refusal)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(symbol, forKey: .symbol)
    try c.encode(changePercent, forKey: .changePercent)
    try c.encode(close, forKey: .close)
    try c.encode(line, forKey: .line)
    try c.encode(marks, forKey: .marks)
    try c.encode(buys, forKey: .buys)
    try c.encodeNullable(netUsd, forKey: .netUsd)
    try c.encodeNullable(refusal, forKey: .refusal)
  }
}

/// GET /backtest/day: the gainers and losers of a past day, biggest rise first.
public struct BacktestDayV1: Codable, Hashable, Sendable {
  public let day: WireDate
  public let key: String?
  /// Whether the rules named by `key` have a result for the day.
  public let counted: Bool
  public let rose: Int
  public let fell: Int
  public let stocks: [BacktestStockRowV1]
  public let trades: [BacktestTradeV1]
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case day, key, counted, rose, fell, stocks, trades
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    day = try c.decode(WireDate.self, forKey: .day)
    key = try c.decodeNullable(String.self, forKey: .key)
    counted = try c.decode(Bool.self, forKey: .counted)
    rose = try c.decode(Int.self, forKey: .rose)
    fell = try c.decode(Int.self, forKey: .fell)
    stocks = try c.decode([BacktestStockRowV1].self, forKey: .stocks)
    trades = try c.decode([BacktestTradeV1].self, forKey: .trades)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(day, forKey: .day)
    try c.encodeNullable(key, forKey: .key)
    try c.encode(counted, forKey: .counted)
    try c.encode(rose, forKey: .rose)
    try c.encode(fell, forKey: .fell)
    try c.encode(stocks, forKey: .stocks)
    try c.encode(trades, forKey: .trades)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}

/// One entry rule on one minute: what it measured and what it asked for, nil when it could not be
/// judged yet.
public struct BacktestCheckV1: Codable, Hashable, Sendable {
  public let rule: String
  public let holds: Bool
  public let value: DecimalString?
  public let limit: DecimalString?

  enum CodingKeys: String, CodingKey {
    case rule, holds, value, limit
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    rule = try c.decode(String.self, forKey: .rule)
    holds = try c.decode(Bool.self, forKey: .holds)
    value = try c.decodeNullable(DecimalString.self, forKey: .value)
    limit = try c.decodeNullable(DecimalString.self, forKey: .limit)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(rule, forKey: .rule)
    try c.encode(holds, forKey: .holds)
    try c.encodeNullable(value, forKey: .value)
    try c.encodeNullable(limit, forKey: .limit)
  }
}

/// The entry rules on one minute: a trade's signal, or for a stock never bought the minute a buy
/// was refused or came closest.
public struct BacktestMomentV1: Codable, Hashable, Sendable {
  public let at: WireTime
  public let refusal: BacktestRefusal?
  public let checks: [BacktestCheckV1]

  enum CodingKeys: String, CodingKey {
    case at, refusal, checks
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    at = try c.decode(WireTime.self, forKey: .at)
    refusal = try c.decodeNullable(BacktestRefusal.self, forKey: .refusal)
    checks = try c.decode([BacktestCheckV1].self, forKey: .checks)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(at, forKey: .at)
    try c.encodeNullable(refusal, forKey: .refusal)
    try c.encode(checks, forKey: .checks)
  }
}

/// Traded minutes in a row: from the start of the first to the end of the last.
public struct BacktestSpanV1: Codable, Hashable, Sendable {
  public let since: WireTime
  public let until: WireTime
}

/// When one entry rule held on this stock.
public struct BacktestSignalV1: Codable, Hashable, Sendable {
  public let rule: String
  /// Whether it is one of the rules simulated; otherwise it is judged by `value`, its limit's
  /// start.
  public let used: Bool
  /// Nil for a flag.
  public let value: String?
  public let spans: [BacktestSpanV1]

  enum CodingKeys: String, CodingKey {
    case rule, used, value, spans
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    rule = try c.decode(String.self, forKey: .rule)
    used = try c.decode(Bool.self, forKey: .used)
    value = try c.decodeNullable(String.self, forKey: .value)
    spans = try c.decode([BacktestSpanV1].self, forKey: .spans)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(rule, forKey: .rule)
    try c.encode(used, forKey: .used)
    try c.encodeNullable(value, forKey: .value)
    try c.encode(spans, forKey: .spans)
  }
}

/// GET /backtest/stock: one stock's past day for the chart. The lines have one value a bar.
public struct BacktestStockV1: Codable, Hashable, Sendable {
  public let day: WireDate
  public let symbol: String
  public let key: String?
  public let counted: Bool
  public let previousClose: DecimalString
  public let close: DecimalString
  public let changePercent: DecimalString
  public let bars: [ChartBarV1]
  public let vwap: [DecimalString]
  public let fastAverage: [DecimalString]
  public let slowAverage: [DecimalString]
  public let trades: [BacktestTradeV1]
  /// One per trade in the order of `trades`; for a stock never bought one, or none when it did not
  /// trade in the buying hours.
  public let moments: [BacktestMomentV1]
  /// Every entry rule that is judged by the minute, in the order of the limits.
  public let signals: [BacktestSignalV1]
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case day, symbol, key, counted, close, bars, vwap, trades, moments, signals
    case previousClose = "previous_close"
    case changePercent = "change_percent"
    case fastAverage = "fast_average"
    case slowAverage = "slow_average"
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    day = try c.decode(WireDate.self, forKey: .day)
    symbol = try c.decode(String.self, forKey: .symbol)
    key = try c.decodeNullable(String.self, forKey: .key)
    counted = try c.decode(Bool.self, forKey: .counted)
    previousClose = try c.decode(DecimalString.self, forKey: .previousClose)
    close = try c.decode(DecimalString.self, forKey: .close)
    changePercent = try c.decode(DecimalString.self, forKey: .changePercent)
    bars = try c.decode([ChartBarV1].self, forKey: .bars)
    vwap = try c.decode([DecimalString].self, forKey: .vwap)
    fastAverage = try c.decode([DecimalString].self, forKey: .fastAverage)
    slowAverage = try c.decode([DecimalString].self, forKey: .slowAverage)
    trades = try c.decode([BacktestTradeV1].self, forKey: .trades)
    moments = try c.decode([BacktestMomentV1].self, forKey: .moments)
    signals = try c.decode([BacktestSignalV1].self, forKey: .signals)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(day, forKey: .day)
    try c.encode(symbol, forKey: .symbol)
    try c.encodeNullable(key, forKey: .key)
    try c.encode(counted, forKey: .counted)
    try c.encode(previousClose, forKey: .previousClose)
    try c.encode(close, forKey: .close)
    try c.encode(changePercent, forKey: .changePercent)
    try c.encode(bars, forKey: .bars)
    try c.encode(vwap, forKey: .vwap)
    try c.encode(fastAverage, forKey: .fastAverage)
    try c.encode(slowAverage, forKey: .slowAverage)
    try c.encode(trades, forKey: .trades)
    try c.encode(moments, forKey: .moments)
    try c.encode(signals, forKey: .signals)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}
