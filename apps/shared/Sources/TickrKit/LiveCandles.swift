import Foundation

/// The bot's newest minutes (GET /chart/live) drawn over GET /chart's candles, whose last minute
/// or two trail the market.
public enum LiveCandles {
  /// When the forming candle closes: the end of the newest of `candles` (at their real times),
  /// in an intraday `interval`, while the bot's newest minutes (`live`) have a minute in progress
  /// inside it. Nil otherwise: a daily or longer candle, no live minutes (a recorded day), no
  /// minute in progress (after the close, or before a quiet symbol's next trade), or a newest
  /// candle that does not hold it.
  public static func formingClose(live: ChartLiveResponseV1?, interval: Timeframe, candles: [Candle]) -> Date? {
    guard interval.isIntraday, let minute = live?.forming?.start.date, let last = candles.last,
      last.start <= minute, minute < last.end else { return nil }
    return last.end
  }

  /// `candles` (one interval, oldest first) with `live`'s closed minutes and the minute in
  /// progress over their end:
  /// - 1m: a live minute replaces the candle with the same start, and a newer one is added.
  /// - Longer intraday intervals: a minute inside the last candle moves its high, low and close
  ///   (not its volume: that candle may already count the minute); minutes after it make new
  ///   candles of the interval, counted as `Candles.candleSpan` counts them, volume included.
  /// - Daily and longer: a minute inside the last candle moves its high, low and close; a minute
  ///   after it waits for /chart to start the new candle.
  /// A minute before the last candle's start changes nothing (except a 1m candle it replaces).
  public static func merge(_ candles: [Candle], live: ChartLiveResponseV1, interval: Timeframe) -> [Candle] {
    let minutes = Candles.chart(live.closed + (live.forming.map { [$0] } ?? []), interval: .m1)
    guard !minutes.isEmpty else { return candles }
    if interval == .m1 { return minuteCandles(candles, minutes) }
    var merged = candles
    let chartEnd = candles.last?.end
    for minute in minutes {
      guard let last = merged.last else {
        if interval.isIntraday { merged.append(started(minute, interval: interval)) }
        continue
      }
      if minute.start < last.start { continue }
      if minute.start < last.end {
        // Volume adds up only in a candle made here from live minutes alone.
        let own = chartEnd.map { last.start >= $0 } ?? true
        merged[merged.count - 1] = folded(last, minute, addingVolume: own)
      } else if interval.isIntraday {
        merged.append(started(minute, interval: interval))
      }
    }
    return merged
  }

  /// 1m candles with the live minutes in place of those with the same start, oldest first.
  private static func minuteCandles(_ candles: [Candle], _ minutes: [Candle]) -> [Candle] {
    var byStart = Dictionary(candles.map { ($0.start, $0) }, uniquingKeysWith: { _, newer in newer })
    for minute in minutes { byStart[minute.start] = minute }
    return byStart.values.sorted { $0.start < $1.start }
  }

  /// The candle of `interval` that `minute` opens.
  private static func started(_ minute: Candle, interval: Timeframe) -> Candle {
    let (start, end) = Candles.candleSpan(minute.start, length: interval.seconds)
    return Candle(
      start: start, end: end, open: minute.open, high: minute.high, low: minute.low, close: minute.close,
      volume: minute.volume, extended: minute.extended, session: minute.session)
  }

  /// `candle` with `minute` folded in: the higher high, the lower low, the minute's close.
  private static func folded(_ candle: Candle, _ minute: Candle, addingVolume: Bool) -> Candle {
    Candle(
      start: candle.start, end: candle.end, open: candle.open, high: max(candle.high, minute.high),
      low: min(candle.low, minute.low), close: minute.close,
      volume: candle.volume + (addingVolume ? minute.volume : .zero), extended: candle.extended,
      session: candle.session)
  }
}
