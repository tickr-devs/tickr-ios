#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TickrDesign

/// When a chart's panes are drawn anew, in a window that is never shown.
@MainActor @Suite struct DrawnAnewAfterZoomTests {
  @MainActor @Observable final class Chart {
    var zoom: Double?
    var pinched = false
    /// Panes drawn so far, and how often what a finger held was let go.
    @ObservationIgnored var panes = 0
    @ObservationIgnored var letGo = 0
  }

  private struct Panes: View {
    let chart: Chart

    var body: some View {
      Color.clear
        .onAppear { chart.panes += 1 }
        .drawnAnewAfterZoom(chart.zoom, pinched: chart.pinched, eased: true) { chart.letGo += 1 }
    }
  }

  static let size = CGSize(width: 200, height: 100)
  static let poll = Duration.milliseconds(20)
  /// Looks until a state is given up, about ten seconds.
  static let polls = 500
  /// Longer than an ease, for a redraw that must not come.
  static let still = Duration.seconds(Tokens.Motion.quickSeconds * 2)

  private func open(_ chart: Chart) async -> NSWindow {
    let window = NSWindow(contentRect: CGRect(origin: .zero, size: Self.size), styleMask: .borderless,
      backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: Panes(chart: chart))
    await wait(window) { chart.panes == 1 }
    return window
  }

  private func wait(_ window: NSWindow, until done: () -> Bool) async {
    for _ in 0..<Self.polls where !done() {
      window.contentView?.layoutSubtreeIfNeeded()
      try? await Task.sleep(for: Self.poll)
    }
  }

  @Test("A step of the zoom draws the panes anew once, after what was held is let go")
  func step() async {
    let chart = Chart()
    let window = await open(chart)
    defer { window.close() }
    chart.zoom = 40
    await wait(window) { chart.panes == 2 }
    #expect(chart.panes == 2 && chart.letGo == 1)
    try? await Task.sleep(for: Self.still)
    #expect(chart.panes == 2)
  }

  @Test("A pinch keeps its panes while the fingers move and draws them anew when they lift")
  func pinch() async {
    let chart = Chart()
    let window = await open(chart)
    defer { window.close() }
    chart.pinched = true
    for zoom in [60.0, 50, 40] {
      window.contentView?.layoutSubtreeIfNeeded()
      try? await Task.sleep(for: Self.poll)
      chart.zoom = zoom
    }
    try? await Task.sleep(for: Self.still)
    #expect(chart.panes == 1)
    chart.pinched = false
    await wait(window) { chart.panes == 2 }
    #expect(chart.panes == 2 && chart.letGo == 1)
  }
}
#endif
