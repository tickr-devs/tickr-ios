import Foundation
import Testing
@testable import TickrKit

@Suite("The chart's window keeps the person's zoom and scroll across new candles")
struct ChartViewportTests {
  static let origin = Date(timeIntervalSince1970: 1_794_841_200)  // 2026-11-16 15:00 UTC
  static let minute: TimeInterval = 60

  /// `count` M1 candles from 15:00 UTC on 2026-11-16 (`origin`).
  func series(_ count: Int) -> ChartSeries {
    let bars = (0..<count).compactMap { index -> BarV1? in
      guard let one = try? DecimalString("1"),
        let start = try? WireTime(String(format: "2026-11-16T%02d:%02d:00.000Z", 15 + index / 60, index % 60))
      else { return nil }
      return BarV1(start: start, open: one, high: one, low: one, close: one, volume: one)
    }
    return ChartSeries(bars: bars, timeframe: .m1)
  }

  @Test("A fitted chart stays fitted over the new candle and today's reserved slots")
  func fittedStaysFitted() {
    var viewport = ChartViewport()
    viewport.fit(series(100), slots: 300)
    viewport.take(series(101), slots: 300, previous: series(100))
    #expect(viewport.isFitted)
    #expect(viewport.visible == 300)
    #expect(viewport.scroll == Self.origin)
  }

  @Test("A replay opens zoomed in at its minute, follows it, and comes back with it")
  func replayFollowsItsMinute() {
    var viewport = ChartViewport()
    viewport.openReplay(series(10), slots: 200)
    #expect(viewport.visible == ChartViewport.defaultVisible && viewport.scroll == Self.origin)
    viewport.take(series(100), slots: 200, previous: series(10))
    let end = Self.origin.addingTimeInterval(100 * Self.minute)
    // The newest candle keeps the free room to its right, so a mark on it is drawn whole.
    let shown = viewport.visible * (1 - ChartViewport.replayRoom)
    #expect(viewport.scroll == end.addingTimeInterval(-shown * Self.minute))
    // Read further back by hand, then the day is moved to before the window.
    viewport.scroll = Self.origin.addingTimeInterval(50 * Self.minute)
    viewport.take(series(20), slots: 200, previous: series(100))
    #expect(viewport.scroll == Self.origin)
  }

  @Test("A replay with few candles a day opens on the whole day")
  func shortReplayFits() {
    var viewport = ChartViewport()
    viewport.openReplay(series(3), slots: 16)
    let whole = 16 / (1 - ChartViewport.replayRoom)
    #expect(viewport.visible == whole && viewport.isFitted)
    // At the day's end it still keeps the room; a chart fitted after the replay has none.
    viewport.take(series(16), slots: 16, previous: series(3))
    #expect(viewport.visible == whole && viewport.scroll == Self.origin)
    viewport.fit(series(16), slots: 16)
    #expect(viewport.visible == 16)
  }

  @Test("Zooming out at the end of the day or going back in it never leaves the window past the range drawn")
  func windowStaysInRange() {
    var viewport = ChartViewport()
    let day = series(200)
    viewport.openReplay(day, slots: 200)
    // Pinched out around the left edge, the end of the day on screen: the whole day, from its start.
    viewport.zoom(to: 1_000, keeping: 0, day)
    #expect(viewport.isFitted && viewport.scroll == Self.origin)
    viewport.openReplay(day, slots: 200)
    viewport.zoom(to: 100, keeping: 0, day)
    #expect(viewport.showsEnd(day))
    let end = Self.origin.addingTimeInterval(200 * Self.minute)
    let free = viewport.scroll.addingTimeInterval(viewport.window(day)).timeIntervalSince(end)
    #expect(abs(free - viewport.window(day) * ChartViewport.replayRoom) < 1)
    // Read further back by hand, then the day is taken back into that window.
    viewport.openReplay(day, slots: 200)
    viewport.scroll = Self.origin.addingTimeInterval(100 * Self.minute)
    viewport.take(series(110), slots: 200, previous: day)
    #expect(viewport.scroll < Self.origin.addingTimeInterval(75 * Self.minute))
    // The usual chart, with today's empty slots after its candles.
    viewport.fit(day, slots: 300)
    viewport.zoom(to: 40, keeping: 1, day)
    viewport.zoom(to: 1_000, keeping: 0, day)
    #expect(viewport.isFitted && viewport.scroll == Self.origin)
    // The button's zoom keeps the right edge: from the first candles and from a window past the range.
    for start in [0, 290] {
      viewport.zoom(to: 40, keeping: 0, day)
      viewport.scroll = Self.origin.addingTimeInterval(Double(start) * Self.minute)
      viewport.zoom(by: 100, day)
      #expect(viewport.isFitted && viewport.scroll == Self.origin)
    }
  }

  @Test("A zoomed window at the live edge follows the new candle to the right edge")
  func liveEdgeFollows() {
    var viewport = ChartViewport()
    viewport.fit(series(100), slots: 100)
    viewport.zoom(by: 0.2, series(100))
    #expect(!viewport.isFitted)
    viewport.followEnd(series(100))
    let visible = viewport.visible
    viewport.take(series(101), slots: 101, previous: series(100))
    #expect(viewport.visible == visible)
    #expect(viewport.showsEnd(series(101)))
  }

  @Test("A window scrolled back stays where the person left it")
  func scrolledBackStays() {
    var viewport = ChartViewport()
    viewport.fit(series(100), slots: 100)
    viewport.zoom(by: 0.2, series(100))
    viewport.scroll = Self.origin.addingTimeInterval(10 * Self.minute)
    let before = viewport
    viewport.take(series(101), slots: 101, previous: series(100))
    #expect(viewport == before)
  }

  @Test("Zooming all the way out again shows the whole range, today's reserve included")
  func zoomOutToFit() {
    var viewport = ChartViewport()
    viewport.fit(series(100), slots: 300)
    viewport.zoom(by: 0.1, series(100))
    #expect(viewport.canZoomOut(series(100)))
    viewport.zoom(by: 100, series(100))
    #expect(viewport.isFitted)
    #expect(!viewport.canZoomOut(series(100)))
  }

  @Test("A pinch zooms around the fingers: the time under them stays, never before the first candle")
  func pinchKeepsTheAnchor() {
    var viewport = ChartViewport()
    viewport.fit(series(100), slots: 100)
    let middle = Self.origin.addingTimeInterval(50 * Self.minute)
    viewport.zoom(to: 20, keeping: 0.5, series(100))
    #expect(viewport.visible == 20)
    #expect(viewport.scroll == middle.addingTimeInterval(-10 * Self.minute))
    viewport.zoom(to: 1_000, keeping: 0.5, series(100))
    #expect(viewport.isFitted)
    #expect(viewport.scroll == Self.origin)
    viewport.zoom(to: 1, keeping: 0, series(100))
    #expect(viewport.visible == ChartViewport.fewestVisible)
  }

  @Test("Back to live shows the chart as it opened: fitted, with the newest candle on screen")
  func backToLive() {
    var viewport = ChartViewport()
    let chart = series(200)
    viewport.fit(chart, slots: 300)
    viewport.zoom(by: 0.2, chart)
    viewport.scroll = Self.origin.addingTimeInterval(Self.minute * 10)
    viewport.backToLive(chart)
    #expect(viewport.isFitted)
    #expect(viewport.visible == 300)
    #expect(viewport.scroll == Self.origin)
    #expect(viewport.showsEnd(chart))
  }

  /// `count` M1 candles of 1.0 from `offset` minutes after `origin` (negative: before it).
  func series(_ count: Int, offset: Int) -> ChartSeries {
    let one = 1.0
    let candles = (0..<count).map { index in
      let start = Self.origin.addingTimeInterval(Double(index + offset) * Self.minute)
      return Candle(start: start, end: start.addingTimeInterval(Self.minute), open: one, high: one, low: one,
        close: one, volume: one)
    }
    return ChartSeries(candles: candles, interval: .m1)
  }

  @Test("Older candles put in front move the window with the candles it showed")
  func olderCandlesKeepTheWindow() {
    var viewport = ChartViewport()
    let shown = series(100, offset: 10)
    viewport.fit(shown, slots: 100)
    viewport.zoom(by: 0.2, shown)
    viewport.scroll = Self.origin.addingTimeInterval(40 * Self.minute)
    // Ten older candles in front, across a gap: drawn back to back, every shown candle moved 20
    // minutes earlier.
    let joined = ChartSeries(candles: series(10, offset: -20).candles + shown.candles, interval: .m1).gapless()
    #expect(ChartPaging.added(joined, before: shown) == 10)
    viewport.take(joined, slots: 110, previous: shown)
    #expect(viewport.scroll == Self.origin.addingTimeInterval(20 * Self.minute))
    // The zoom reaches out over all 110 candles, and the window is not taken for fitted.
    #expect(!viewport.isFitted)
    viewport.zoom(to: 1_000, keeping: 0, joined)
    #expect(viewport.visible == 110)
    // A new candle at the end is no candle in front.
    #expect(ChartPaging.added(series(101, offset: 10), before: shown) == nil)
  }

  @Test("Older candles put in front are found by real start while the newest candle changes")
  func olderCandlesWhileTheEndMoves() {
    let one = 1.0
    let grown = 2.0
    func candle(_ offset: Int, close: Double) -> Candle {
      let start = Self.origin.addingTimeInterval(Double(offset) * Self.minute)
      return Candle(start: start, end: start.addingTimeInterval(Self.minute), open: one, high: grown, low: one,
        close: close, volume: one)
    }
    let shownOffsets = Array(10..<110)
    let shown = ChartSeries(candles: shownOffsets.map { candle($0, close: one) }, interval: .m1).gapless()
    // Ten older candles across a gap, the newest candle grown and one more added during the read.
    let olderOffsets = Array(-30 ..< -20)
    let read = olderOffsets.map { candle($0, close: one) } + shownOffsets.dropLast().map { candle($0, close: one) }
      + [candle(109, close: grown), candle(110, close: grown)]
    let joined = ChartSeries(candles: read, interval: .m1).gapless()
    #expect(ChartPaging.added(joined, before: shown) == olderOffsets.count)
    // Drawn back to back, the first shown candle now sits ten minutes after the older first one.
    #expect(ChartPaging.shift(joined, after: shown) == -30 * Self.minute)
    var viewport = ChartViewport()
    viewport.fit(shown, slots: shown.candles.count)
    viewport.zoom(by: 0.2, shown)
    viewport.scroll = Self.origin.addingTimeInterval(40 * Self.minute)
    viewport.take(joined, slots: joined.candles.count, previous: shown)
    #expect(viewport.scroll == Self.origin.addingTimeInterval(10 * Self.minute))
    // Another timeframe, or a first candle no longer there, is nothing in front.
    #expect(ChartPaging.added(ChartSeries(candles: read, interval: .m5), before: shown) == nil)
    #expect(ChartPaging.added(ChartSeries(candles: Array(read.dropFirst(11)), interval: .m1), before: shown) == nil)
  }

  @Test("The window nears the start within one screen of the first candle")
  func nearsStart() {
    var viewport = ChartViewport()
    let chart = series(200)
    viewport.fit(chart, slots: 200)
    viewport.zoom(by: 0.2, chart)
    viewport.followEnd(chart)
    #expect(!viewport.nearsStart(chart))
    viewport.scroll = Self.origin.addingTimeInterval(10 * Self.minute)
    #expect(viewport.nearsStart(chart))
  }
}
