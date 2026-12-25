import Foundation

/// Other symbols drawn over the shown one by their change in percent: every line starts at 0% at
/// the chart's left edge, so shares of different prices can be compared.
public struct ChartComparison: Equatable, Sendable {
  /// Symbols compared at once, one for each of the design's comparison colours.
  public static let most = 4

  /// A compared symbol with its candles.
  public struct Other: Equatable, Sendable {
    public let symbol: String
    /// Its place among the comparison colours, 0..<`most`; kept while others come and go.
    public let place: Int
    let candles: [Candle]

    public init(symbol: String, place: Int, candles: [Candle]) {
      self.symbol = symbol
      self.place = place
      self.candles = candles
    }
  }

  let closes: [Double]
  let others: [Priced]

  struct Priced: Equatable, Sendable {
    let symbol: String
    let place: Int
    /// Its price at each of the shown symbol's candles; nil before its first trade.
    let closes: [Double?]
  }

  /// `candles` are the shown symbol's, `others` each compared symbol's of the same length, all with
  /// real times, oldest first. A minute in which a compared symbol did not trade keeps its last price.
  public init(candles: [Candle], others: [Other]) {
    closes = candles.map(\.close)
    self.others = others.map { other in
      var next = other.candles.startIndex
      var last: Double?
      return Priced(symbol: other.symbol, place: other.place, closes: candles.map { candle in
        while next < other.candles.endIndex, other.candles[next].start < candle.end {
          last = other.candles[next].close
          next += 1
        }
        return last
      })
    }
  }

  /// One compared symbol's line.
  public struct Line: Equatable, Sendable, Identifiable {
    public let symbol: String
    public let place: Int
    /// Its place on the shown symbol's price scale at each candle; nil before its first trade. A
    /// symbol that traded only before the screen keeps its last price, a flat line at 0%.
    public let prices: [Double?]

    public var id: String { symbol }
  }

  /// The lines when the candles `shown` (their indices) are on screen: 0% is at the first of them. A
  /// symbol that began to trade later starts at 0% at its first candle there.
  public func lines(_ shown: Range<Int>) -> [Line] {
    let shown = shown.clamped(to: closes.indices)
    guard let first = shown.first, closes[first] > 0 else { return [] }
    return others.map { other in
      let base = other.closes[shown].lazy.compactMap(\.self).first ?? 0
      let prices = other.closes.map { close in base > 0 ? close.map { closes[first] * $0 / base } : nil }
      return Line(symbol: other.symbol, place: other.place, prices: prices)
    }
  }

  /// The change `price` of the shown symbol's scale stands for on the percent axis, as a fraction.
  public func change(_ price: Double, _ shown: Range<Int>) -> Double? {
    guard let first = shown.clamped(to: closes.indices).first, closes[first] > 0 else { return nil }
    return price / closes[first] - 1
  }
}
