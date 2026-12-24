import Foundation

extension APIClient {
  /// The newest page of `range` as of `day` (GET /chart): the latest one with no day, else the page
  /// that ends on that recorded day. The bot then builds every candle from the days up to it, so
  /// the week, month or quarter that holds the day never carries a price from after it.
  public func chart(
    symbol: String, interval: Timeframe, range: ChartRange, through day: WireDate?
  ) async throws -> ChartV1 {
    try await chart(symbol: symbol, interval: interval, range: range, before: day?.adding(days: 1))
  }
}

extension ChartV1 {
  /// This page with the candles of `older` that open before its first one put in front, and the
  /// paging carried on from `older` (its `nextBefore`): an older page read while scrolling back,
  /// or the pages already read kept under a fresh newest page. Nil when `older` is of another
  /// symbol, interval or range, which never joins.
  public func prepending(_ older: ChartV1) -> ChartV1? {
    guard older.symbol == symbol, older.interval == interval, older.range == range else { return nil }
    let earlier = bars.first.map { first in older.bars.filter { $0.start.date < first.start.date } } ?? older.bars
    // An older page read by `before` carries the paging on, even with no candles; pages kept under
    // a fresh newest page carry it on only when they reach further back than it does.
    let paging = older.before != nil || !earlier.isEmpty ? older.nextBefore : nextBefore
    return ChartV1(page: self, bars: earlier + bars, nextBefore: paging)
  }

  /// `page` with `bars` and `nextBefore` in place of its own.
  init(page: ChartV1, bars: [ChartBarV1], nextBefore: WireDate?) {
    symbol = page.symbol
    interval = page.interval
    range = page.range
    source = page.source
    cachedAt = page.cachedAt
    cause = page.cause
    causeCodes = page.causeCodes
    self.bars = bars
    previousAfterCandles = page.previousAfterCandles
    before = page.before
    self.nextBefore = nextBefore
    apiVersion = page.apiVersion
  }
}

/// Keeping a scrolled chart still while older candles come in front of it.
public enum ChartPaging {
  /// How many candles `series` has in front of the first one `previous` showed, found by that
  /// candle's real start; nil when none came in front (or it is gone, or the timeframe changed).
  /// Only the front is compared, so a newest candle that grew or was added during the older read
  /// still counts.
  public static func added(_ series: ChartSeries, before previous: ChartSeries) -> Int? {
    guard series.timeframe == previous.timeframe, let first = previous.starts.first,
      let index = series.starts.firstIndex(of: first), index > 0
    else { return nil }
    return index
  }

  /// How far the drawn times of the candles `previous` showed moved when older ones came in front
  /// (`added`); nil when nothing came in front. A window over them moves as far to stay on them.
  public static func shift(_ series: ChartSeries, after previous: ChartSeries) -> TimeInterval? {
    guard let added = added(series, before: previous), series.candles.indices.contains(added),
      let shown = previous.candles.first
    else { return nil }
    return series.candles[added].start.timeIntervalSince(shown.start)
  }
}
