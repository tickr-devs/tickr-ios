import AppKit
import SwiftUI
import Testing
import TickrDesign
@testable import TickrKit
@testable import TickrScreens

/// The stretch the Chart screen really draws after a zoom, on the demo day the apps carry, in a window
/// that is never shown.
@MainActor
@Suite("The Chart screen draws the stretch it zoomed to", .serialized)
struct ChartZoomTests {
  static let size = CGSize(width: 1280, height: 860)
  static let offscreen = CGPoint(x: -20000, y: -20000)
  /// Presses of ⌘=, each after the one before has settled.
  static let presses = 4
  /// The = key of a US keyboard.
  static let equalsKey: UInt16 = 24
  static let poll = Duration.milliseconds(100)
  /// Looks until a state is given up, about twenty seconds.
  static let polls = 200
  /// Longer than a zoom's ease and the redraw after it.
  static let settles = Duration.seconds(Tokens.Motion.quickSeconds * 2)
  /// How far from the plot's right edge the newest candle's slot may end, in points.
  static let slack = 2.0

  /// How far the newest candle's slot ends from the right edge of the plot on screen, and how wide a
  /// slot is, in points; nil before the chart is drawn.
  private static func newest(_ drawings: DrawingSession) -> (gap: Double, slot: Double)? {
    guard let plane = drawings.plane, plane.candles.count > 1, let last = plane.candles.last,
      let first = plane.candles.first, let end = plane.point(.init(time: last.start, price: last.close)),
      let start = plane.point(.init(time: first.start, price: first.close)) else { return nil }
    let slot = Double(end.x - start.x) / Double(plane.candles.count - 1)
    return (Double(plane.size.width - end.x) - slot / 2, slot)
  }

  private static func zoomIn(_ window: NSWindow) throws -> Bool {
    window.performKeyEquivalent(with: try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
      modifierFlags: .command, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "=",
      charactersIgnoringModifiers: "=", isARepeat: false, keyCode: equalsKey)))
  }

  @Test("Every press of the zoom button ends at the newest candle")
  func presses() async throws {
    let model = AppModel(baseURL: DemoDay.address), chart = ChartModel()
    model.openingPlayed = true
    model.section = .chart
    model.start()
    defer { model.stop() }
    let window = NSWindow(contentRect: CGRect(origin: Self.offscreen, size: Self.size), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentViewController = NSHostingController(rootView: ChartView().environment(model).environment(chart)
      .frame(width: Self.size.width, height: Self.size.height))
    defer {
      window.contentViewController = nil
      window.close()
    }
    for _ in 0..<Self.polls where Self.newest(chart.drawings) == nil { try await Task.sleep(for: Self.poll) }
    try await Task.sleep(for: Self.settles)
    var slot = try #require(Self.newest(chart.drawings)).slot
    for _ in 0..<Self.presses {
      #expect(try Self.zoomIn(window))
      try await Task.sleep(for: Self.settles)
      let shown = try #require(Self.newest(chart.drawings))
      #expect(shown.slot > slot)
      #expect(abs(shown.gap) < Self.slack)
      slot = shown.slot
    }
  }
}
