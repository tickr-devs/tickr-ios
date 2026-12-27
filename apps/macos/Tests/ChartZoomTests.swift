import AppKit
import SwiftUI
import Testing
import TickrDesign
@testable import TickrKit
@testable import TickrScreens

/// The stretch a zoomed chart really draws, in a window that is never shown.
@MainActor
@Suite("A zoomed chart draws the stretch it zoomed to", .serialized)
struct ChartZoomTests {
  @MainActor @Observable final class Zoom {
    var viewport = Viewport()
  }

  private struct Host: View {
    @Bindable var zoom: Zoom
    let plot: ChartPlot
    let pointer: ChartPointer
    let drawings: DrawingSession

    var body: some View {
      CandleChart(plot: plot, lines: ChartZoomTests.lines, marks: [], levels: [], decisions: [], live: false,
        viewport: $zoom.viewport, pointer: pointer, drawings: drawings)
    }
  }

  static let lines = ChartLines(kind: .candles, vwap: false, fastEMA: false, slowEMA: false, movingAverages: false,
    bollinger: false, volume: true, macd: false, rsi: false, stochastic: false, obv: false, atr: false, extremes: false)
  static let size = CGSize(width: 900, height: 600)
  static let offscreen = CGPoint(x: -20000, y: -20000)
  /// Minutes of the day drawn.
  static let minutes = 240
  static let poll = Duration.milliseconds(50)
  /// Looks until a state is given up, about ten seconds.
  static let polls = 200
  /// How far from the plot's right edge the newest candle's right side may stand, in points.
  static let slack = 2.0

  private static func plot() throws -> ChartPlot {
    let bars = try (0..<minutes).map { minute in
      let price = try DecimalString(minute.isMultiple(of: 2) ? "10" : "11")
      return BarV1(start: try WireTime(String(format: "2026-11-16T%02d:%02d:00.000Z", 15 + minute / 60, minute % 60)),
        open: price, high: try DecimalString("12"), low: try DecimalString("9"), close: price,
        volume: try DecimalString("100"))
    }
    return ChartPlot(bars: bars, timeframe: .m1, revision: 0)
  }

  /// Where the newest candle's right side stands from the right edge of the plot on screen, and how
  /// wide a candle is, in points; nil before the chart is drawn.
  private static func newest(_ plot: ChartPlot, _ drawings: DrawingSession) -> (gap: Double, step: Double)? {
    guard let plane = drawings.plane, let last = plot.candles.last, let first = plot.candles.first,
      let end = plane.point(.init(time: last.start, price: last.close)),
      let start = plane.point(.init(time: first.start, price: first.close)) else { return nil }
    let step = Double(end.x - start.x) / Double(plot.candles.count - 1)
    return (Double(plane.size.width - end.x) - step / 2, step)
  }

  @Test("Steps of the zoom button end at the newest candle")
  func buttonSteps() async throws {
    let zoom = Zoom(), plot = try Self.plot(), drawings = DrawingSession()
    let window = NSWindow(contentRect: CGRect(origin: Self.offscreen, size: Self.size), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentViewController = NSHostingController(rootView: Host(zoom: zoom, plot: plot, pointer: ChartPointer(),
      drawings: drawings).frame(width: Self.size.width, height: Self.size.height))
    defer {
      window.contentViewController = nil
      window.close()
    }
    for _ in 0..<Self.polls where drawings.plane == nil { try await Task.sleep(for: Self.poll) }
    let whole = try #require(Self.newest(plot, drawings))
    while zoom.viewport.canZoomIn(total: plot.slots) { zoom.viewport.zoomIn(total: plot.slots) }
    // The ease and the redraw after it.
    try await Task.sleep(for: .seconds(Tokens.Motion.quickSeconds))
    for _ in 0..<Self.polls {
      if let shown = Self.newest(plot, drawings), shown.step > whole.step * 2, abs(shown.gap) < Self.slack { break }
      try await Task.sleep(for: Self.poll)
    }
    let shown = try #require(Self.newest(plot, drawings))
    #expect(shown.step > whole.step * 2)
    #expect(abs(shown.gap) < Self.slack)
  }
}
