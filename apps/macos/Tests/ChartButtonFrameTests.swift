import AppKit
import SwiftUI
import Testing
import TickrDesign
@testable import TickrScreens

/// Where the button over a chart lies, as the labels that keep clear of it are told, in a window that is
/// never shown.
@Suite("The button over the chart")
@MainActor
struct ChartButtonFrameTests {
  @MainActor @Observable final class Chart {
    var zoom: Double?
    var button: CGRect?
    /// Buttons that came and went so far.
    @ObservationIgnored var came = 0
    @ObservationIgnored var went = 0
  }

  private struct Panes: View {
    @Bindable var chart: Chart

    var body: some View {
      Color.clear
        .overlay(alignment: .bottomTrailing) {
          Color.clear
            .frame(width: ChartButtonFrameTests.side, height: ChartButtonFrameTests.side)
            .coversPlates($chart.button)
            .onAppear { chart.came += 1 }
            .onDisappear { chart.went += 1 }
        }
        .coordinateSpace(.named(ChartMarkPlates.space))
        .drawnAnewAfterZoom(chart.zoom, pinched: false, eased: true) {}
    }
  }

  static let size = CGSize(width: 200, height: 100)
  /// The button's side, in points.
  static let side: CGFloat = 30
  static let poll = Duration.milliseconds(20)
  /// Looks until a state is given up, about ten seconds.
  static let polls = 500

  private func wait(_ window: NSWindow, until done: () -> Bool) async {
    for _ in 0..<Self.polls where !done() {
      window.contentView?.layoutSubtreeIfNeeded()
      try? await Task.sleep(for: Self.poll)
    }
  }

  @Test("Panes drawn anew after a zoom still know where their button lies")
  func afterAZoom() async {
    let chart = Chart()
    let window = NSWindow(contentRect: CGRect(origin: .zero, size: Self.size), styleMask: .borderless,
      backing: .buffered, defer: true)
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: Panes(chart: chart))
    defer { window.close() }
    let corner = CGRect(x: Self.size.width - Self.side, y: Self.size.height - Self.side,
      width: Self.side, height: Self.side)
    await wait(window) { chart.button != nil }
    #expect(chart.button == corner)
    chart.zoom = 40
    await wait(window) { chart.came == 2 && chart.went == 1 }
    #expect(chart.came == 2 && chart.went == 1)
    #expect(chart.button == corner)
  }
}
