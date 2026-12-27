import AppKit
import SwiftUI
import TickrDesign
@testable import TickrKit
@testable import TickrScreens

/// The Chart screen on the demo day the apps carry, in windows that are never shown.
@MainActor
struct DemoChart {
  static let size = CGSize(width: 1280, height: 860)
  static let offscreen = CGPoint(x: -20000, y: -20000)
  static let poll = Duration.milliseconds(100)
  /// Looks until a state is given up, about twenty seconds.
  static let polls = 200
  /// Longer than a zoom's ease and the redraw after it.
  static let settles = Duration.seconds(Tokens.Motion.quickSeconds * 2)

  let model = AppModel(baseURL: DemoDay.address)
  let chart = ChartModel()

  /// Reads the demo day until `stop`.
  func start() {
    model.openingPlayed = true
    model.section = .chart
    model.start()
  }

  func stop() { model.stop() }

  /// The screen built anew in a window, once its candles are drawn and `ready`.
  func open(ready: @MainActor () -> Bool = { true }) async throws -> NSWindow {
    let window = NSWindow(contentRect: CGRect(origin: Self.offscreen, size: Self.size), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentViewController = NSHostingController(rootView: ChartView().environment(model).environment(chart)
      .frame(width: Self.size.width, height: Self.size.height))
    for _ in 0..<Self.polls where chart.drawings.plane == nil || !ready() { try await Task.sleep(for: Self.poll) }
    try await Task.sleep(for: Self.settles)
    return window
  }

  func close(_ window: NSWindow) {
    window.contentViewController = nil
    window.close()
  }
}
