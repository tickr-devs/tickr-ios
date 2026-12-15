import Foundation

// Swift mirror of chart-live-response-v1 in src/tickr/api/contract.py (GET /chart/live): the
// newest minutes of one charted symbol from the bot's own market data stream, which the chart
// draws over GET /chart's closed candles (those trail the market by a minute or two).

/// One symbol's newest minutes; prices in USD, volume in shares.
public struct ChartLiveResponseV1: Codable, Hashable, Sendable {
  /// When the API answered.
  public let servedAt: WireTime
  public let symbol: String
  /// When the bot last wrote its minutes.
  public let writtenAt: WireTime
  /// The newest closed minutes, oldest first.
  public let closed: [ChartBarV1]
  /// The minute in progress; nil before its first trade.
  public let forming: ChartBarV1?
  /// When the current minute closes, sent whether or not `forming` has a trade yet.
  public let formingEndsAt: WireTime
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case symbol, closed, forming
    case servedAt = "served_at"
    case writtenAt = "written_at"
    case formingEndsAt = "forming_ends_at"
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    servedAt = try c.decode(WireTime.self, forKey: .servedAt)
    symbol = try c.decode(String.self, forKey: .symbol)
    writtenAt = try c.decode(WireTime.self, forKey: .writtenAt)
    closed = try c.decode([ChartBarV1].self, forKey: .closed)
    forming = try c.decodeNullable(ChartBarV1.self, forKey: .forming)
    formingEndsAt = try c.decode(WireTime.self, forKey: .formingEndsAt)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(servedAt, forKey: .servedAt)
    try c.encode(symbol, forKey: .symbol)
    try c.encode(writtenAt, forKey: .writtenAt)
    try c.encode(closed, forKey: .closed)
    try c.encodeNullable(forming, forKey: .forming)
    try c.encode(formingEndsAt, forKey: .formingEndsAt)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}

extension APIClient {
  /// The bot's newest minutes of `symbol` (GET /chart/live); asking for them keeps the bot
  /// following the symbol.
  public func chartLive(symbol: String) async throws -> ChartLiveResponseV1 {
    try await perform(request(path: Self.chartLivePath, query: [(Self.symbolQuery, symbol)], body: nil), expect: Self.ok)
  }
}
