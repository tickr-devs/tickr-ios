import SwiftUI
import Testing
import TickrDesign
@testable import TickrKit
@testable import TickrScreens
import UIKit

/// The time labels under the Mac screens' chart, as an iPad and the unfolded iPhone Duo draw it.
@MainActor
@Suite(.serialized) struct ZoomedTimeLabelsTests {
  @MainActor @Observable final class Shown {
    var viewport = Viewport()
  }

  private struct Screen: View {
    @Bindable var shown: Shown
    let plot: ChartPlot
    let pointer = ChartPointer()
    let drawings = DrawingSession()

    var body: some View {
      CandleChart(
        plot: plot,
        lines: ChartLines(kind: .candles, vwap: false, fastEMA: false, slowEMA: false, movingAverages: false,
          bollinger: false, volume: false, macd: false, rsi: false, stochastic: false, obv: false, atr: false,
          extremes: false),
        marks: [], levels: [], decisions: [], live: false, viewport: $shown.viewport, pointer: pointer,
        drawings: drawings)
        .frame(width: ZoomedTimeLabelsTests.size.width, height: ZoomedTimeLabelsTests.size.height)
        .background(Color.black)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }
  }

  private static let size = CGSize(width: 380, height: 400)
  private static let poll = Duration.milliseconds(100)
  /// Looks until a state is given up, about ten seconds.
  private static let polls = 100
  /// Longer than a zoom's ease and the redraw after it.
  private static let settles = Duration.seconds(Tokens.Motion.quickSeconds * 4)
  /// A pixel this bright, of 255, belongs to a label: the ground is black.
  private static let ink: UInt8 = 60

  /// Four hours of minutes from the opening, 09:30 in New York, between 9.90 and 10.10; the last one
  /// closes at `newest`.
  private static func plot(newest: String = "10") throws -> ChartPlot {
    let last = 239
    let bars = try (0...last).map { minute in
      let clock = 14 * 60 + 30 + minute
      let close = minute == last ? newest : "10"
      return BarV1(
        start: try WireTime(String(format: "2026-11-16T%02d:%02d:00.000Z", clock / 60, clock % 60)),
        open: try DecimalString("10"), high: try DecimalString("10.1"),
        low: try DecimalString(minute == last ? newest : "9.9"), close: try DecimalString(close),
        volume: try DecimalString("100"))
    }
    return ChartPlot(bars: bars, timeframe: .m1, revision: 0)
  }

  /// The lowest `height` points of the chart left of its price scale, in shades of grey.
  private static func strip(_ window: UIWindow, height: CGFloat) throws -> [UInt8] {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let strip = CGSize(width: size.width - CandleChart.axisLabelWidth, height: height)
    let image = UIGraphicsImageRenderer(size: strip, format: format).image { _ in
      window.drawHierarchy(in: CGRect(origin: CGPoint(x: 0, y: height - size.height), size: window.bounds.size),
        afterScreenUpdates: true)
    }
    let picture = try #require(image.cgImage)
    var grey = [UInt8](repeating: 0, count: picture.width * picture.height)
    try grey.withUnsafeMutableBytes { bytes in
      let context = try #require(CGContext(data: bytes.baseAddress, width: picture.width, height: picture.height,
        bitsPerComponent: 8, bytesPerRow: picture.width, space: CGColorSpaceCreateDeviceGray(),
        bitmapInfo: CGImageAlphaInfo.none.rawValue))
      context.draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
    }
    return grey
  }

  /// Whether anything is written in the lower half of the time labels' row, under every line's end.
  private static func labelled(_ window: UIWindow) throws -> Bool {
    try strip(window, height: Tokens.Chart.timeAxisHeight / 2).contains { $0 > ink }
  }

  /// The chart of `plot` in a window of its own, once its time labels are drawn.
  private static func open(_ plot: ChartPlot, _ shown: Shown) async throws -> UIWindow {
    let scene = try #require(UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: size)
    window.rootViewController = UIHostingController(rootView: Screen(shown: shown, plot: plot))
    window.isHidden = false
    for _ in 0..<polls where try !labelled(window) { try await Task.sleep(for: poll) }
    try #require(try labelled(window), "the whole range has its labels")
    return window
  }

  @Test("A zoomed chart keeps its time labels")
  func labelsAfterAZoom() async throws {
    let plot = try Self.plot(), shown = Shown()
    let window = try await Self.open(plot, shown)
    defer { window.isHidden = true }
    shown.viewport.show(Double(plot.slots) / 2, total: plot.slots)
    try #require(shown.viewport.shown(total: plot.slots) != nil)
    try await Task.sleep(for: Self.settles)
    #expect(try Self.labelled(window))
  }

  @Test("Scrolled back, a newest close just under the scale draws no line through the time labels")
  func lastPriceUnderTheScale() async throws {
    // The scale ends at 9.884: the first close lies in the labels' row under it, the second far below.
    let rows = try await [Self.zoomedBack(newest: "9.878"), Self.zoomedBack(newest: "8")]
    #expect(rows[0] == rows[1])
  }

  /// The time labels' row of a chart zoomed to its first half hour, whose newest close is `newest`.
  private static func zoomedBack(newest: String) async throws -> [UInt8] {
    let plot = try plot(newest: newest), shown = Shown()
    let window = try await open(plot, shown)
    defer { window.isHidden = true }
    shown.viewport = Viewport(visible: 30, position: plot.candles.first?.start)
    try await Task.sleep(for: settles)
    return try strip(window, height: Tokens.Chart.timeAxisHeight)
  }
}
