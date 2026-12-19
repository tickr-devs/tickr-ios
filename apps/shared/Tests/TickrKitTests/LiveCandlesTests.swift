import Foundation
import Testing
@testable import TickrKit

@Suite("The bot's newest minutes over GET /chart's candles")
struct LiveCandlesTests {
  /// A chart-v1 bar at `start` (UTC) with `ohlcv`: open, high, low, close and volume.
  func bar(_ start: String, _ ohlcv: [String]) -> String {
    """
    {"start": "\(start)", "open": "\(ohlcv[0])", "high": "\(ohlcv[1])", "low": "\(ohlcv[2])",
     "close": "\(ohlcv[3])", "volume": "\(ohlcv[4])", "extended": false, "session": "regular"}
    """
  }

  func chart(_ interval: String, _ bars: [String], symbol: String = "ABCD", before: String? = nil) throws -> ChartV1 {
    let page = before.map { #", "before": "\#($0)""# } ?? ""
    let json = """
      {"symbol": "\(symbol)", "interval": "\(interval)", "range": "1d", "source": "massive",
       "cached_at": null, "cause": null, "bars": [\(bars.joined(separator: ","))]\(page), "api_version": 1}
      """
    return try Wire.decoder().decode(ChartV1.self, from: Data(json.utf8))
  }

  func live(closed: [String], forming: String?) throws -> ChartLiveResponseV1 {
    let json = """
      {"served_at": "2026-12-15T15:03:20.000Z", "symbol": "ABCD", "written_at": "2026-12-15T15:03:19.000Z",
       "closed": [\(closed.joined(separator: ","))], "forming": \(forming ?? "null"),
       "forming_ends_at": "2026-12-15T15:04:00.000Z", "api_version": 1}
      """
    return try Wire.decoder().decode(ChartLiveResponseV1.self, from: Data(json.utf8))
  }

  @Test("The forming candle closes at the newest candle's end while a live minute forms inside it")
  func formingClose() throws {
    let chart = try chart("5m", [bar("2026-12-15T15:00:00.000Z", ["10", "10.5", "9.8", "10.2", "500"])])
    let candles = ChartSeries(chart: chart).candles
    let end = try #require(candles.last?.end)
    #expect(end == Date(timeIntervalSince1970: 1_797_347_100))
    let forming = try live(closed: [], forming: bar("2026-12-15T15:03:00.000Z", ["10.2", "10.3", "10.1", "10.2", "5"]))
    #expect(LiveCandles.formingClose(live: forming, interval: .m5, candles: candles) == end)
    #expect(LiveCandles.formingClose(live: nil, interval: .m5, candles: candles) == nil)
    #expect(LiveCandles.formingClose(live: forming, interval: .d1, candles: candles) == nil)
    #expect(LiveCandles.formingClose(live: forming, interval: .m5, candles: []) == nil)
  }

  @Test("No countdown without a minute in progress, or when it lies past the newest candle")
  func nothingForming() throws {
    let chart = try chart("5m", [bar("2026-12-15T15:00:00.000Z", ["10", "10.5", "9.8", "10.2", "500"])])
    let candles = ChartSeries(chart: chart).candles
    let quiet = try live(closed: [bar("2026-12-15T15:02:00.000Z", ["10.2", "10.7", "10.1", "10.6", "40"])], forming: nil)
    #expect(LiveCandles.formingClose(live: quiet, interval: .m5, candles: candles) == nil)
    let later = try live(closed: [], forming: bar("2026-12-15T15:07:00.000Z", ["10.2", "10.3", "10.1", "10.2", "5"]))
    #expect(LiveCandles.formingClose(live: later, interval: .m5, candles: candles) == nil)
  }

  @Test("1m: a live minute replaces the candle with its start, newer minutes and the forming one follow")
  func minutes() throws {
    let chart = try chart("1m", [
      bar("2026-12-15T15:00:00.000Z", ["10", "11", "9", "10.5", "100"]),
      bar("2026-12-15T15:01:00.000Z", ["10.5", "10.6", "10.4", "10.5", "50"]),
    ])
    let live = try live(
      closed: [
        bar("2026-12-15T15:01:00.000Z", ["10.5", "10.9", "10.4", "10.8", "80"]),
        bar("2026-12-15T15:02:00.000Z", ["10.8", "11", "10.7", "10.9", "60"]),
      ],
      forming: bar("2026-12-15T15:03:00.000Z", ["10.9", "11.2", "10.9", "11.1", "20"]))
    let series = ChartSeries(chart: chart, live: live)
    #expect(series.candles.map(\.close) == [10.5, 10.8, 10.9, 11.1])
    #expect(series.candles.map(\.volume) == [100, 80, 60, 20])
    #expect(series.fastEMA.count == 4)
  }

  @Test("5m: minutes inside the last candle move its high, low and close, not its volume")
  func insideLast() throws {
    let chart = try chart("5m", [bar("2026-12-15T15:00:00.000Z", ["10", "10.5", "9.8", "10.2", "500"])])
    let live = try live(
      closed: [bar("2026-12-15T15:02:00.000Z", ["10.2", "10.7", "10.1", "10.6", "40"])],
      forming: bar("2026-12-15T15:03:00.000Z", ["10.6", "10.6", "9.5", "9.9", "30"]))
    let candle = try #require(ChartSeries(chart: chart, live: live).candles.last)
    #expect(candle.open == 10)
    #expect(candle.high == 10.7)
    #expect(candle.low == 9.5)
    #expect(candle.close == 9.9)
    #expect(candle.volume == 500)
  }

  @Test("5m: minutes after the last candle start new candles of the interval, volume summed")
  func afterLast() throws {
    let chart = try chart("5m", [bar("2026-12-15T14:55:00.000Z", ["10", "10.5", "9.8", "10.2", "500"])])
    let live = try live(
      closed: [
        bar("2026-12-15T15:00:00.000Z", ["10.2", "10.4", "10.1", "10.3", "40"]),
        bar("2026-12-15T15:01:00.000Z", ["10.3", "10.6", "10.3", "10.5", "60"]),
      ],
      forming: bar("2026-12-15T15:05:00.000Z", ["10.5", "10.5", "10.4", "10.4", "10"]))
    let candles = ChartSeries(chart: chart, live: live).candles
    #expect(candles.count == 3)
    #expect(candles[1].start == (try WireTime("2026-12-15T15:00:00.000Z").date))
    #expect(candles[1].end == (try WireTime("2026-12-15T15:05:00.000Z").date))
    #expect(candles[1].open == 10.2)
    #expect(candles[1].high == 10.6)
    #expect(candles[1].close == 10.5)
    #expect(candles[1].volume == 100)
    #expect(candles[2].close == 10.4)
  }

  @Test("Daily: today's candle follows the minutes; a minute past it waits for GET /chart")
  func daily() throws {
    let chart = try chart("1d", [bar("2026-12-15T05:00:00.000Z", ["10", "11", "9", "10.5", "9000"])])
    let today = try live(closed: [], forming: bar("2026-12-15T20:59:00.000Z", ["10.5", "11.5", "10.5", "11.4", "5"]))
    let candle = try #require(ChartSeries(chart: chart, live: today).candles.last)
    #expect(candle.high == 11.5)
    #expect(candle.close == 11.4)
    #expect(candle.volume == 9000)
    let tomorrow = try live(closed: [], forming: bar("2026-12-16T14:30:00.000Z", ["12", "12", "12", "12", "5"]))
    #expect(ChartSeries(chart: chart, live: tomorrow).candles.count == 1)
  }

  @Test("Minutes before the last candle and an empty answer change nothing")
  func nothing() throws {
    let chart = try chart("5m", [bar("2026-12-15T15:00:00.000Z", ["10", "10.5", "9.8", "10.2", "500"])])
    let old = try live(closed: [bar("2026-12-15T14:58:00.000Z", ["1", "99", "0.5", "1", "1"])], forming: nil)
    #expect(ChartSeries(chart: chart, live: old).candles == ChartSeries(chart: chart).candles)
    let empty = try live(closed: [], forming: nil)
    #expect(ChartSeries(chart: chart, live: empty).candles == ChartSeries(chart: chart).candles)
  }

  @Test("An older page or another symbol's chart is drawn without the live minutes")
  func onlyTheNewestPage() throws {
    let bars = [bar("2026-12-12T15:00:00.000Z", ["10", "10.5", "9.8", "10.2", "500"])]
    let live = try live(closed: [], forming: bar("2026-12-15T15:03:00.000Z", ["11", "11", "11", "11", "5"]))
    let older = try chart("5m", bars, before: "2026-12-15")
    #expect(ChartSeries(chart: older, live: live).candles == ChartSeries(chart: older).candles)
    let other = try chart("5m", bars, symbol: "WXYZ")
    #expect(ChartSeries(chart: other, live: live).candles == ChartSeries(chart: other).candles)
  }

  @Test("An empty chart: intraday minutes make its first candles, daily ones add none")
  func emptyChart() throws {
    let live = try live(
      closed: [bar("2026-12-15T15:01:00.000Z", ["10", "10.2", "9.9", "10.1", "40"])],
      forming: bar("2026-12-15T15:03:00.000Z", ["10.1", "10.4", "10.1", "10.3", "10"]))
    let candles = ChartSeries(chart: try chart("5m", []), live: live).candles
    #expect(candles.count == 1)
    #expect(candles.first?.start == (try WireTime("2026-12-15T15:00:00.000Z").date))
    #expect(candles.first?.high == 10.4)
    #expect(candles.first?.close == 10.3)
    #expect(candles.first?.volume == 50)
    #expect(ChartSeries(chart: try chart("1d", []), live: live).candles.isEmpty)
  }

  @Test("A warmed chart takes the minutes on today's chart, never through a recorded day")
  func warmChart() throws {
    let chart = try chart("5m", [bar("2026-12-15T15:00:00.000Z", ["10", "10.5", "9.8", "10.2", "500"])])
    let live = try live(closed: [], forming: bar("2026-12-15T15:03:00.000Z", ["10.2", "11", "10.2", "10.9", "5"]))
    #expect(WarmChart(chart: chart, warmup: nil, live: live).series.candles.last?.close == 10.9)
    let recorded = WarmChart(chart: chart, warmup: nil, through: try WireDate("2026-12-15"), live: live)
    #expect(recorded.series.candles.last?.close == 10.2)
    let older = try self.chart("5m", [bar("2026-12-12T15:00:00.000Z", ["10", "10.5", "9.8", "10.2", "500"])],
      before: "2026-12-15")
    #expect(WarmChart(chart: older, warmup: nil, live: live).series.candles.map(\.close) == [10.2])
    let other = try self.chart("5m", [bar("2026-12-15T15:00:00.000Z", ["10", "10.5", "9.8", "10.2", "500"])],
      symbol: "WXYZ")
    #expect(WarmChart(chart: other, warmup: nil, live: live).series.candles.last?.close == 10.2)
  }

  @Test("A warm-up and the live minutes together: the warm-up is cut off, the minutes stay")
  func warmupAndLive() throws {
    let warmup = try chart("5m", [
      bar("2026-12-12T20:55:00.000Z", ["9", "9.5", "8.8", "9.2", "100"]),
      bar("2026-12-15T15:00:00.000Z", ["10", "10.5", "9.8", "10.2", "500"]),
    ])
    let chart = try chart("5m", [bar("2026-12-15T15:00:00.000Z", ["10", "10.5", "9.8", "10.2", "500"])])
    let live = try live(closed: [], forming: bar("2026-12-15T15:06:00.000Z", ["10.2", "10.3", "10.2", "10.3", "5"]))
    let warm = WarmChart(chart: chart, warmup: warmup, live: live)
    #expect(warm.warmupCount == 1)
    #expect(warm.series.candles.map(\.close) == [10.2, 10.3])
    #expect(warm.atr.count == 2)
  }
}
