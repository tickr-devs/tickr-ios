import Foundation
import Testing
@testable import TickrKit

@Suite("A pinch scales the window it began at, until the chart turns")
struct ChartPinchTests {
  /// A hundred M1 candles, and a window of forty of them in the middle.
  private let series: ChartSeries
  private let viewport: ChartViewport

  init() throws {
    let one = try DecimalString("1")
    let bars = try (0..<100).map { index in
      BarV1(start: try WireTime(String(format: "2026-11-16T%02d:%02d:00.000Z", 15 + index / 60, index % 60)),
        open: one, high: one, low: one, close: one, volume: one)
    }
    series = ChartSeries(bars: bars, timeframe: .m1)
    var viewport = ChartViewport()
    viewport.fit(series, slots: 100)
    viewport.zoom(to: 40, keeping: 0.5, series)
    self.viewport = viewport
  }

  @Test("Every event scales the first window, so its steps do not add up")
  func scalesItsStart() throws {
    var pinch = ChartPinch(from: viewport, framed: true)
    pinch.stand(framed: true)
    #expect(try #require(pinch.window(magnification: 1.6, anchor: 0.5, series)).visible == 25)
    let zoomed = try #require(pinch.window(magnification: 2, anchor: 0.5, series))
    #expect(zoomed.visible == 20)
    // The time in the middle stays there.
    let middle = viewport.scroll.addingTimeInterval(viewport.window(series) / 2)
    #expect(zoomed.scroll.addingTimeInterval(zoomed.window(series) / 2) == middle)
  }

  @Test("It is over once the chart turns", arguments: [true, false])
  func endsOnTurn(framed: Bool) {
    var pinch = ChartPinch(from: viewport, framed: framed)
    pinch.stand(framed: !framed)
    #expect(pinch.window(magnification: 2, anchor: 0.5, series) == nil)
  }

  @Test("Turning back does not resume it")
  func staysOver() {
    var pinch = ChartPinch(from: viewport, framed: true)
    pinch.stand(framed: false)
    pinch.stand(framed: true)
    #expect(pinch.window(magnification: 2, anchor: 0.5, series) == nil)
  }
}
