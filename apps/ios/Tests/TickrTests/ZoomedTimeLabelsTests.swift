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

  /// Four hours of minutes from the opening, 09:30 in New York, at one price.
  private static func plot() throws -> ChartPlot {
    let price = try DecimalString("10")
    let bars = try (0..<240).map { minute in
      let clock = 14 * 60 + 30 + minute
      return BarV1(
        start: try WireTime(String(format: "2026-11-16T%02d:%02d:00.000Z", clock / 60, clock % 60)),
        open: price, high: price, low: price, close: price, volume: try DecimalString("100"))
    }
    return ChartPlot(bars: bars, timeframe: .m1, revision: 0)
  }

  /// Whether anything is written in the lower half of the time labels' row, under every line's end.
  private static func labelled(_ window: UIWindow) throws -> Bool {
    let row = Tokens.Chart.timeAxisHeight / 2
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let strip = CGSize(width: size.width - CandleChart.axisLabelWidth, height: row)
    let image = UIGraphicsImageRenderer(size: strip, format: format).image { _ in
      window.drawHierarchy(in: CGRect(origin: CGPoint(x: 0, y: row - size.height), size: window.bounds.size),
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
    return grey.contains { $0 > ink }
  }

  @Test("A zoomed chart keeps its time labels")
  func labelsAfterAZoom() async throws {
    let plot = try Self.plot()
    let shown = Shown()
    let scene = try #require(UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: Self.size)
    window.rootViewController = UIHostingController(rootView: Screen(shown: shown, plot: plot))
    window.isHidden = false
    defer { window.isHidden = true }
    for _ in 0..<Self.polls where try !Self.labelled(window) { try await Task.sleep(for: Self.poll) }
    try #require(try Self.labelled(window), "the whole range has its labels")

    shown.viewport.show(Double(plot.slots) / 2, total: plot.slots)
    try #require(shown.viewport.shown(total: plot.slots) != nil)
    try await Task.sleep(for: Self.settles)
    #expect(try Self.labelled(window))
  }
}
