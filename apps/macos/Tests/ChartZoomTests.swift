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
  /// Looks until the chart's first drawing is given up, about ten seconds.
  static let polls = 200
  /// Looks at a slow machine's last redraw before the drawing counts as wrong.
  static let looks = 10
  /// One pixel of so many is compared in each direction.
  static let grid = 3
  /// Presses of the zoom button, each after the one before has settled.
  static let presses = 4
  /// How long a press settles beyond its ease.
  static let settles = Duration.milliseconds(500)
  /// Share of the picture that may differ between two drawings of one stretch.
  static let sameShare = 0.01
  /// Share of the picture that another stretch changes at least.
  static let otherShare = 0.03
  /// Difference of a colour channel, of 255, from which a pixel differs.
  static let channelStep = 24

  /// Today with its rest kept empty after the newest candle, so that candle is not where the chart ends.
  private static func plot() throws -> ChartPlot {
    let bars = (0..<minutes).map { minute in
      let start = String(format: "2026-11-16T%02d:%02d:00.000Z", 15 + minute / 60, minute % 60)
      // Every stretch of the day looks different.
      let price = 20 + minute * 37 % 41
      return """
        {"start": "\(start)", "open": "\(price)", "high": "\(price + 2)", "low": "\(price - 2)",
         "close": "\(price + 1)", "volume": "100", "extended": false, "session": "regular"}
        """
    }
    let chart = """
      {"symbol": "ABCD", "interval": "1m", "range": "1d", "source": "demo", "cached_at": null, "cause": null,
       "api_version": 1, "bars": [\(bars.joined(separator: ","))]}
      """
    let session = """
      {"day": "2026-11-16", "regular_open": "2026-11-16T14:30:00.000Z",
       "last_entry_at": "2026-11-16T20:30:00.000Z", "flatten_at": "2026-11-16T20:50:00.000Z",
       "regular_close": "2026-11-16T21:00:00.000Z", "premarket_open": "2026-11-16T09:00:00.000Z",
       "extended_close": "2026-11-17T01:00:00.000Z"}
      """
    let plot = ChartPlot(chart: try Wire.decoder().decode(ChartV1.self, from: Data(chart.utf8)),
      today: SessionSpan(try Wire.decoder().decode(SessionTimesV1.self, from: Data(session.utf8))), revision: 0)
    try #require(plot.drawnEnd > (plot.candles.last?.end ?? .distantFuture))
    return plot
  }

  /// A window that shows the chart at `zoom` and is never on screen.
  private static func window(_ zoom: Zoom, _ plot: ChartPlot, _ drawings: DrawingSession) async throws -> NSWindow {
    let window = NSWindow(contentRect: CGRect(origin: offscreen, size: size), styleMask: .borderless,
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentViewController = NSHostingController(rootView: Host(zoom: zoom, plot: plot, pointer: ChartPointer(),
      drawings: drawings).frame(width: size.width, height: size.height))
    for _ in 0..<polls where drawings.plane == nil { try await Task.sleep(for: poll) }
    try #require(drawings.plane != nil)
    try await Task.sleep(for: settles)
    return window
  }

  private static func picture(_ window: NSWindow) throws -> NSBitmapImageRep {
    let view = try #require(window.contentView)
    let picture = try #require(view.bitmapImageRepForCachingDisplay(in: view.bounds))
    view.cacheDisplay(in: view.bounds, to: picture)
    return picture
  }

  /// Share of the pixels that differ between two pictures.
  private static func difference(_ one: NSBitmapImageRep, _ other: NSBitmapImageRep) throws -> Double {
    try #require(one.pixelsWide == other.pixelsWide && one.pixelsHigh == other.pixelsHigh)
    try #require(one.bytesPerRow == other.bytesPerRow && one.samplesPerPixel == other.samplesPerPixel)
    let first = try #require(one.bitmapData), second = try #require(other.bitmapData)
    var differ = 0, compared = 0
    for row in stride(from: 0, to: one.pixelsHigh, by: grid) {
      for column in stride(from: 0, to: one.pixelsWide, by: grid) {
        let at = row * one.bytesPerRow + column * one.samplesPerPixel
        compared += 1
        for sample in at..<(at + one.samplesPerPixel) where abs(Int(first[sample]) - Int(second[sample])) > channelStep {
          differ += 1
          break
        }
      }
    }
    return Double(differ) / Double(compared)
  }

  @Test("Presses of the zoom button end at the chart opened at that zoom")
  func buttonSteps() async throws {
    let plot = try Self.plot(), zoom = Zoom()
    let stepped = try await Self.window(zoom, plot, DrawingSession())
    defer { stepped.close() }
    let whole = try Self.picture(stepped)
    // The window asked for: a chart that draws another one says so in its own viewport.
    let same = Zoom()
    for _ in 0..<Self.presses {
      try #require(same.viewport.canZoomIn(total: plot.slots))
      same.viewport.zoomIn(total: plot.slots)
      zoom.viewport.zoomIn(total: plot.slots)
      try await Task.sleep(for: .seconds(Tokens.Motion.quickSeconds) + Self.settles)
    }
    let opened = try await Self.window(same, plot, DrawingSession())
    defer { opened.close() }
    let expected = try Self.picture(opened)
    #expect(try Self.difference(whole, expected) > Self.otherShare)
    var differs = try Self.difference(Self.picture(stepped), expected)
    for _ in 0..<Self.looks where differs > Self.sameShare {
      try await Task.sleep(for: Self.settles)
      differs = try Self.difference(Self.picture(stepped), expected)
    }
    print("MEASURE mac", differs, zoom.viewport, same.viewport)
    #expect(differs <= Self.sameShare)
  }
}
