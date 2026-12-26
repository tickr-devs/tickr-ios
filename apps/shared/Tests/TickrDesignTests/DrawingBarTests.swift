#if canImport(AppKit)
import AppKit
import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

/// The bar of the drawing tool takes the place of the chart's controls: were it taller than they are,
/// the chart would jump when the tool opens.
@MainActor
@Suite struct DrawingBarTests {
  /// Room for every kind of drawing on one line, in points.
  static let width: CGFloat = 700

  @Test("The bar is no taller than the controls, with and without a selected drawing")
  func height() throws {
    let chip = Button { } label: { Text(verbatim: "5m") }.buttonStyle(.chip(selected: true))
    let zoom = Button { } label: { Image(systemName: "plus") }.buttonStyle(.icon(compact: true))
    let controls = NSHostingView(rootView: HStack { chip; zoom }).fittingSize.height
    var selected = DrawingBoard()
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let candle = Candle(start: start, end: start.addingTimeInterval(60), open: 45, high: 60, low: 40, close: 55, volume: 1)
    let plane = try #require(ChartPlane(candles: [candle], origin: 10, step: 20, prices: 0...100,
      size: CGSize(width: 200, height: 100)))
    selected.choose(.level)
    _ = selected.touch(CGPoint(x: 10, y: 10), on: plane)
    selected.release(on: plane)
    #expect(selected.selected != nil)
    for board in [DrawingBoard(), selected] {
      let bar = DrawingBar(board: .constant(board), wide: true) {}.frame(width: Self.width)
      #expect(NSHostingView(rootView: bar).fittingSize.height <= controls)
    }
  }
}
#endif
