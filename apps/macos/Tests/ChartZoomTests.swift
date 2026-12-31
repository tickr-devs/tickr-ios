import AppKit
import Testing
@testable import TickrKit
@testable import TickrScreens

/// The stretch the Chart screen really draws after a zoom, on the demo day the apps carry, in a window
/// that is never shown.
@MainActor
@Suite("The Chart screen draws the stretch it zoomed to", .serialized)
struct ChartZoomTests {
  /// Presses of ⌘=, each after the one before stands.
  static let presses = 4
  /// The = key of a US keyboard.
  static let equalsKey: UInt16 = 24
  /// How far from the plot's right edge the newest candle's slot may end, in points.
  static let slack = 2.0
  /// Looks in a row at one stretch before it counts as standing: longer than a zoom's ease and the
  /// redraw after it. Looks, not time, because a busy machine can hold the redraw back past any time,
  /// but not past looks that take turns with it on the main actor.
  static let standingLooks = Int(DemoChart.settles / DemoChart.poll)

  /// How far the newest candle's slot ends from the right edge of the plot on screen, and how wide a
  /// slot is, in points; nil before the chart is drawn.
  private static func newest(_ drawings: DrawingSession) -> (gap: Double, slot: Double)? {
    guard let plane = drawings.plane, plane.candles.count > 1, let last = plane.candles.last,
      let first = plane.candles.first, let end = plane.point(.init(time: last.start, price: last.close)),
      let start = plane.point(.init(time: first.start, price: first.close)) else { return nil }
    let slot = Double(end.x - start.x) / Double(plane.candles.count - 1)
    return (Double(plane.size.width - end.x) - slot / 2, slot)
  }

  /// The stretch once it is closer than `slot` and stands, right or wrong; the last one seen when the
  /// looks run out.
  private static func standing(_ drawings: DrawingSession, closerThan slot: Double) async throws
    -> (gap: Double, slot: Double)? {
    var last = newest(drawings), looks = 0
    for _ in 0..<DemoChart.polls where looks < standingLooks {
      try await Task.sleep(for: DemoChart.poll)
      let now = newest(drawings)
      if let now, let last, now.slot > slot, now == last { looks += 1 } else { looks = 0 }
      last = now
    }
    return last
  }

  private static func zoomIn(_ window: NSWindow) throws -> Bool {
    window.performKeyEquivalent(with: try #require(NSEvent.keyEvent(with: .keyDown, location: .zero,
      modifierFlags: .command, timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: "=",
      charactersIgnoringModifiers: "=", isARepeat: false, keyCode: equalsKey)))
  }

  @Test("Every press of the zoom button ends at the newest candle")
  func presses() async throws {
    let demo = DemoChart(), chart = demo.chart
    demo.start()
    defer { demo.stop() }
    let window = try await demo.open()
    defer { demo.close(window) }
    var slot = try #require(Self.newest(chart.drawings)).slot
    for _ in 0..<Self.presses {
      #expect(try Self.zoomIn(window))
      let shown = try #require(try await Self.standing(chart.drawings, closerThan: slot))
      #expect(shown.slot > slot)
      #expect(abs(shown.gap) < Self.slack)
      slot = shown.slot
    }
  }
}
