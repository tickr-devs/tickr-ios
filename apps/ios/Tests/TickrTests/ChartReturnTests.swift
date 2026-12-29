import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

/// The iPhone's chart when another tab was open and its own comes back, in the system's tab view.
@MainActor
@Suite(.serialized) struct ChartReturnTests {
  @MainActor @Observable final class Tabs {
    var chosen = 0
    var viewport = ChartViewport()
    /// How many times the chart appeared so far.
    @ObservationIgnored var appeared = 0
  }

  private struct Screen: View {
    @Bindable var tabs: Tabs
    let series: ChartSeries

    var body: some View {
      TabView(selection: $tabs.chosen) {
        Tab(value: 0) {
          CandleChart(series: series, times: .day, studies: CandleStudies(candles: []),
            readoutShapes: ReadoutShapes(series.candles), atr: [], trades: [], position: nil, events: [],
            lines: CandleChart.Lines(), viewport: $tabs.viewport, drawings: DrawingSession())
            .onAppear { tabs.appeared += 1 }
        } label: { EmptyView() }
        Tab(value: 1) { Color.clear } label: { EmptyView() }
      }
    }
  }

  private static let size = CGSize(width: 402, height: 874)
  private static let poll = Duration.milliseconds(20)
  /// Looks until a state is given up, about ten seconds.
  private static let polls = 500

  private func settles(_ window: UIWindow, _ done: () -> Bool) async -> Bool {
    for _ in 0..<Self.polls where !done() {
      window.layoutIfNeeded()
      try? await Task.sleep(for: Self.poll)
    }
    return done()
  }

  @Test("A zoomed chart keeps its window when its tab comes back; a new one opens on the whole range")
  func keepsTheWindow() async throws {
    let series = ChartSeries(bars: try fixture(BarsV1.self, "bars-v1.json").bars, timeframe: .m1)
    let tabs = Tabs()
    let scene = try #require(UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: Self.size)
    window.rootViewController = UIHostingController(rootView: Screen(tabs: tabs, series: series))
    window.isHidden = false
    defer { window.isHidden = true }

    try #require(await settles(window) { tabs.appeared == 1 && tabs.viewport.scroll == series.candles.first?.start })
    #expect(tabs.viewport.isFitted)
    // One candle fewer than the whole range: a zoom whatever the fixture's length.
    var zoomed = tabs.viewport
    zoomed.visible -= 1
    tabs.viewport = zoomed
    try #require(!zoomed.isFitted)
    tabs.chosen = 1
    try? await Task.sleep(for: .seconds(1))
    tabs.chosen = 0
    try #require(await settles(window) { tabs.appeared == 2 })
    // What the chart does on appearing is in by the next turn of the run loop.
    try? await Task.sleep(for: Self.poll)
    #expect(tabs.viewport.visible == zoomed.visible)
  }
}
