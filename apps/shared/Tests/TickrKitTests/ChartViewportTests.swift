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
    // Ten older candles in front: in drawn time every candle moved 20 minutes earlier.
    let joined = series(110, offset: -20)
    #expect(ChartPaging.added(joined.candles, before: shown.candles) == 10)
    viewport.take(joined, slots: 110, previous: shown)
    #expect(viewport.scroll == Self.origin.addingTimeInterval(20 * Self.minute))
    // The zoom reaches out over all 110 candles, and the window is not taken for fitted.
    #expect(!viewport.isFitted)
    viewport.zoom(to: 1_000, keeping: 0, joined)
    #expect(viewport.visible == 110)
    // A new candle at the end is no candle in front.
    #expect(ChartPaging.added(series(101, offset: 10).candles, before: shown.candles) == nil)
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
