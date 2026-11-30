import AppKit
import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// Temporary measurement: how long the app's main thread takes to redraw each screen after the
/// appearance changes, on the fixtures, in windows drawn offscreen. Runs only with
/// `TICKR_THEME_TIMING=1`.
@MainActor
@Suite(.serialized)
struct ThemeTimingTests {
  static let key = "TICKR_THEME_TIMING"
  static let settle: Duration = .seconds(3)
  static let statusPoll: Duration = .milliseconds(100)
  static let offscreen = CGPoint(x: -20000, y: -20000)
  static let rounds = 6
  static let settingsHeight: CGFloat = 600

  @Test func timing() async throws {
    guard ProcessInfo.processInfo.environment[Self.key] != nil else { return }
    let model = PreviewAPI.model()
    Container.shared.appModel.register { model }
    let chart = Container.shared.chartModel()
    while model.status == nil { try await Task.sleep(for: Self.statusPoll) }
    let size = CGSize(width: TickrMacApp.defaultWidth, height: TickrMacApp.defaultHeight)
    var lines: [String] = []
    for section in AppSection.allCases {
      model.section = section
      let root = RootView().environment(model).environment(chart).tint(Palette.info)
      lines.append("section \(section.rawValue): \(try await measure(root, size: size))")
    }
    for tab in SettingsTab.allCases {
      let view = SettingsView(tab: tab).environment(model).tint(Palette.info)
      lines.append("settings \(tab.rawValue): "
        + (try await measure(view, size: CGSize(width: SettingsView.width, height: Self.settingsHeight))))
    }
    print("theme-timing:\n" + lines.joined(separator: "\n"))
  }

  /// Milliseconds of each appearance switch until the window is laid out and drawn again.
  private func measure(_ view: some View, size: CGSize) async throws -> String {
    let frame = CGRect(origin: Self.offscreen, size: size)
    let window = NSWindow(contentRect: frame, styleMask: [.titled, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.contentViewController = NSHostingController(rootView: view)
    window.setFrame(frame, display: true)
    window.orderFrontRegardless()
    try await Task.sleep(for: Self.settle)
    defer {
      window.contentViewController = nil
      window.close()
    }
    var times: [Double] = []
    let clock = ContinuousClock()
    for round in 0..<Self.rounds {
      let name: NSAppearance.Name = round % 2 == 0 ? .darkAqua : .aqua
      let elapsed = clock.measure { Self.switchAppearance(name, window: window) }
      times.append(Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1000)
      try await Task.sleep(for: .milliseconds(300))
    }
    return times.map { String(format: "%.0f", $0) }.joined(separator: " ") + " ms"
  }

  /// Sets the appearance and lets SwiftUI apply it: the next pass of the run loop, then layout and drawing.
  private static func switchAppearance(_ name: NSAppearance.Name, window: NSWindow) {
    NSApplication.shared.appearance = NSAppearance(named: name)
    RunLoop.current.run(until: Date.now)
    window.contentView?.layoutSubtreeIfNeeded()
    window.displayIfNeeded()
    CATransaction.flush()
  }
}
