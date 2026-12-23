import Foundation

// Swift mirror of chart-v1 in src/tickr/api/contract.py: candles of any US stock from market
// data, in a chosen interval (`Timeframe`) over a chosen range (GET /chart).

/// How far back a chart-v1 read reaches.
public enum ChartRange: String, Codable, Sendable, CaseIterable {
  case oneDay = "1d"
  case fiveDays = "5d"
  case oneMonth = "1m"
  case threeMonths = "3m"
  case oneYear = "1y"
  /// Five years: the read of the Week, Month and Qtr periods (`ChartPeriod`).
  case fiveYears = "5y"

  /// The ranges the range picker offers, shortest first.
  public static let offered: [ChartRange] = [.oneDay, .fiveDays, .oneMonth, .threeMonths, .oneYear]

  /// Candle lengths the apps offer for this range, shortest first (the Chart boards of the
  /// design): pairs GET /chart serves, without those that give only a few candles (1M in
  /// monthly candles) or thousands (5D in M1 candles).
  public var intervals: [Timeframe] {
    switch self {
    case .oneDay: [.m1, .m5, .m30, .h1]
    case .fiveDays: [.m5, .m30, .h1]
    case .oneMonth: [.d1]
    case .threeMonths: [.d1, .w1]
    case .oneYear: [.d1, .w1, .mo1]
    case .fiveYears: [.w1, .mo1, .q1]
    }
  }

  /// The interval a range opens on when the one chosen before is not offered (mockup v113): Day
  /// shows its whole extended session in 5-minute candles, 5D in 30-minute ones; the longer
  /// ranges their shortest.
  public var openingInterval: Timeframe {
    switch self {
    case .oneDay: .m5
    case .fiveDays: .m30
    case .oneMonth, .threeMonths, .oneYear, .fiveYears: intervals.first ?? .d1
    }
  }

  /// `chosen` when this range offers it, else the interval the range opens on: a read of this
  /// range never asks GET /chart for a pair it refuses (1d candles over one day).
  public func interval(keeping chosen: Timeframe) -> Timeframe {
    intervals.contains(chosen) ? chosen : openingInterval
  }

  /// A longer range in the same candles whose earlier candles warm the lines and studies up,
  /// so they start at the left edge of this range (RSI 14 needs 14 candles before its first
  /// value); nil when there is none (the longest range, intraday candles).
  public func warmup(for interval: Timeframe) -> ChartRange? {
    switch self {
    case .oneMonth, .threeMonths: interval.isIntraday ? nil : .oneYear
    case .oneDay, .fiveDays, .oneYear, .fiveYears: nil
    }
  }
}

/// The part of the day an intraday candle lies in, by the bot's session calendar.
public enum ChartSession: String, KnownDecodable, Codable, Hashable, Sendable {
  /// From the pre-market open (04:00 New York) to the regular open.
  case pre
  /// The regular session (09:30 to 16:00, or the half day's close).
  case regular
  /// From the regular close to the extended close (20:00, or 17:00 on a half day).
  case after
}

/// One candle; prices in USD, volume in shares.
public struct ChartBarV1: Codable, Hashable, Sendable {
  public let start: WireTime
  public let open: DecimalString
  public let high: DecimalString
  public let low: DecimalString
  public let close: DecimalString
  public let volume: DecimalString
  /// Whether the candle lies outside the regular session (pre-market or after hours).
  public let extended: Bool
  /// Which part of the day it lies in; nil for daily candles and from an API older than the key.
  public let session: ChartSession?

  enum CodingKeys: String, CodingKey {
    case start, open, high, low, close, volume, extended, session
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    start = try c.decode(WireTime.self, forKey: .start)
    open = try c.decode(DecimalString.self, forKey: .open)
    high = try c.decode(DecimalString.self, forKey: .high)
    low = try c.decode(DecimalString.self, forKey: .low)
    close = try c.decode(DecimalString.self, forKey: .close)
    volume = try c.decode(DecimalString.self, forKey: .volume)
    extended = try c.decode(Bool.self, forKey: .extended)
    session = try c.decodeKnownIfPresent(ChartSession.self, forKey: .session)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(start, forKey: .start)
    try c.encode(open, forKey: .open)
    try c.encode(high, forKey: .high)
    try c.encode(low, forKey: .low)
    try c.encode(close, forKey: .close)
    try c.encode(volume, forKey: .volume)
    try c.encode(extended, forKey: .extended)
    try c.encodeNullable(session, forKey: .session)
  }
}

/// Candles of `symbol`, oldest first; empty with `cause` when the source returned none.
public struct ChartV1: Codable, Hashable, Sendable {
  public let symbol: String
  public let interval: Timeframe
  public let range: ChartRange
  /// Where the candles came from.
  public let source: String
  /// When the bot last fetched them; nil when it never did.
  public let cachedAt: WireTime?
  public let cause: String?
  /// The codes of `cause` (added after version 1 shipped: empty from an older API).
  public let causeCodes: [ReasonV1]
  public let bars: [ChartBarV1]
  /// On a 1d range while its session runs, the after-hours candles the session before had in
  /// this interval: today's after-hours reserves as many slots (mockup v113). Nil otherwise
  /// (added after version 1 shipped).
  public let previousAfterCandles: Int?
  /// The New York date this page ends before (its candles are of earlier days); nil for the
  /// latest page (added after version 1 shipped).
  public let before: WireDate?
  /// The `before` of the page just older than this one; nil when nothing older is served: the
  /// apps stop paging back (added after version 1 shipped).
  public let nextBefore: WireDate?
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case symbol, interval, range, source, cause, bars, before
    case cachedAt = "cached_at"
    case apiVersion = "api_version"
    case causeCodes = "cause_codes"
    case previousAfterCandles = "previous_after_candles"
    case nextBefore = "next_before"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    symbol = try c.decode(String.self, forKey: .symbol)
    interval = try c.decode(Timeframe.self, forKey: .interval)
    range = try c.decode(ChartRange.self, forKey: .range)
    source = try c.decode(String.self, forKey: .source)
    cachedAt = try c.decodeNullable(WireTime.self, forKey: .cachedAt)
    cause = try c.decodeNullable(String.self, forKey: .cause)
    causeCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .causeCodes) ?? []
    bars = try c.decode([ChartBarV1].self, forKey: .bars)
    previousAfterCandles = try c.decodeIfPresent(Int.self, forKey: .previousAfterCandles)
    before = try c.decodeIfPresent(WireDate.self, forKey: .before)
    nextBefore = try c.decodeIfPresent(WireDate.self, forKey: .nextBefore)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(symbol, forKey: .symbol)
    try c.encode(interval, forKey: .interval)
    try c.encode(range, forKey: .range)
    try c.encode(source, forKey: .source)
    try c.encodeNullable(cachedAt, forKey: .cachedAt)
    try c.encodeNullable(cause, forKey: .cause)
    try c.encode(causeCodes, forKey: .causeCodes)
    try c.encode(bars, forKey: .bars)
    try c.encodeNullable(previousAfterCandles, forKey: .previousAfterCandles)
    try c.encodeNullable(before, forKey: .before)
    try c.encodeNullable(nextBefore, forKey: .nextBefore)
    try c.encode(apiVersion, forKey: .apiVersion)
  }

  /// Why there are no candles, in the person's language (the bot's words for an unknown code).
  public var causeText: String? { ApiText.prose(causeCodes, text: cause) }
}

public extension ChartV1 {
  /// Whether this Day answer holds the session of New York date `day`: GET /chart's 1d range is
  /// the latest session whose pre-market has begun, which before 04:00 is the day before.
  func holdsSession(of day: WireDate) -> Bool {
    guard range == .oneDay else { return false }
    guard let first = bars.first else { return false }
    return WireDate(newYorkDateOf: first.start.date) == day
  }
}
