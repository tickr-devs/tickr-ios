import Foundation
import TickrKit

/// What a chart's candles are read of.
struct ChartReading: Equatable {
  let endpoint: APIClient.Endpoint
  let symbol: String?
  let day: WireDate
  let live: Bool
  let range: ChartRange
  let interval: Timeframe

  /// The recorded day a range beyond one day ends on; nil on today.
  var through: WireDate? { live ? nil : day }
}

extension ChartModel {
  /// Reads the candles of `reading`, again and again while they still change, until cancelled.
  func keepReading(_ reading: ChartReading) async {
    guard let symbol = reading.symbol else { return }
    let endpoint = reading.endpoint, day = reading.day, live = reading.live, interval = reading.interval
    guard reading.range == .oneDay else {
      // Market data over several sessions or months, ending on the shown day: only today's intraday
      // candles (five sessions) still change.
      repeat {
        await loadRange(
          endpoint: endpoint, symbol: symbol, interval: interval, range: reading.range, through: reading.through)
        guard live, interval.isIntraday else { return }
        try? await Task.sleep(for: .seconds(Pace.chartSeconds))
      } while !Task.isCancelled
      return
    }
    repeat {
      // Today's session from market data, every session of it; a recorded day from the capture.
      if live {
        await loadToday(endpoint: endpoint, symbol: symbol, interval: interval, day: day)
      } else {
        await load(endpoint: endpoint, symbol: symbol, day: day)
      }
      await loadDecisions(endpoint: endpoint, symbol: symbol, day: day)
      guard live else { return }
      // Market data is read at the chart's own pace (the bot keeps it a while); the capture's at
      // the bars' pace.
      try? await Task.sleep(for: .seconds(dayChart != nil ? Pace.chartSeconds : Pace.barsSeconds))
    } while !Task.isCancelled
  }

  /// Reads the page before the first candle when the zoomed `window` is within one screen of it.
  /// Returns how far the shown candles moved (their drawn times move when older ones come in
  /// front); nil while nothing was read.
  func readOlder(_ reading: ChartReading, shown plot: ChartPlot?, in window: Viewport) async -> TimeInterval? {
    guard reading.range != .oneDay, hasOlder, let symbol = reading.symbol, let plot, let position = window.position,
      let shown = window.shown(total: plot.candles.count), let first = plot.candles.first,
      position <= first.start.addingTimeInterval(shown * plot.timeframe.seconds)
    else { return nil }
    let before = plot.series
    await loadOlder(endpoint: reading.endpoint, symbol: symbol, interval: reading.interval, range: reading.range)
    guard let after = self.plot(timeframe: reading.interval, range: reading.range, through: reading.through) else { return nil }
    return ChartPaging.shift(after.series, after: before)
  }
}
