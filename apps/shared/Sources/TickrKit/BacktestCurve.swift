import Foundation

/// The running total of a run over its days, ready to draw: each day takes the same width and only
/// its trading hours count, so nights and weekends leave no gap.
public struct BacktestCurve: Hashable, Sendable {
  public struct Point: Hashable, Sendable {
    /// Days since the start of the first one, with the part of the day passed.
    public let at: Double
    public let total: Double
  }

  /// The bot's trading day, as minutes of the day: 04:00 and 20:00.
  static let opens = 240.0
  static let closes = 1200.0

  public let days: [WireDate]
  /// Starts at zero.
  public let points: [Point]

  public init(_ run: BacktestRunV1) {
    let days = run.days.map(\.day)
    let places = Dictionary(days.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
    self.days = days
    points = [Point(at: 0, total: 0)] + run.curve.compactMap { point in
      guard let place = places[WireDate(newYorkDateOf: point.at.date)] else { return nil }
      let midnight = WireDate.newYork.startOfDay(for: point.at.date)
      let minute = point.at.date.timeIntervalSince(midnight) / BacktestStock.minute
      let passed = min(max((minute - Self.opens) / (Self.closes - Self.opens), 0), 1)
      return Point(at: Double(place) + passed, total: point.totalUsd.double)
    }
  }
}

extension BacktestSummaryV1 {
  /// Hundredths in a whole.
  static let hundred: Decimal = 100

  /// Trades that ended in plus, in percent; nil without a trade.
  public var wonPercent: Decimal? { buys > 0 ? Decimal(won) / Decimal(buys) * Self.hundred : nil }

  /// Dollars won for each one lost; nil when nothing was lost.
  public var gainPerLoss: Decimal? { lostUsd.value > 0 ? gainedUsd.value / lostUsd.value : nil }
}
