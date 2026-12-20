import Foundation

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
  /// How many candles `candles` has in front of `previous`, when it is `previous` with older
  /// candles put in front (it starts earlier, and the same candles follow); nil otherwise.
  public static func added(_ candles: [Candle], before previous: [Candle]) -> Int? {
    // Drawn times start at the first candle's real start: only older candles move it earlier.
    let added = candles.count - previous.count
    guard added > 0, let first = candles.first, let previousFirst = previous.first, first.start < previousFirst.start
    else { return nil }
    let same = zip(candles[added...], previous).allSatisfy { new, old in
      new.open == old.open && new.high == old.high && new.low == old.low && new.close == old.close
        && new.volume == old.volume
    }
    return same ? added : nil
  }

  /// How far the drawn times of the candles `previous` showed moved when older ones came in front
  /// (`added`); nil when nothing came in front. A window over them moves as far to stay on them.
  public static func shift(_ candles: [Candle], after previous: [Candle]) -> TimeInterval? {
    guard let added = added(candles, before: previous) else { return nil }
    return candles[added].start.timeIntervalSince(previous[0].start)
  }
}
