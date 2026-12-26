import Foundation
import Observation
import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

/// Answers the chart's and the replay's reads from the contract's fixtures; anything else is refused.
private struct ReplayDayStub: APITransport {
  static let fixtures = [
    "/bars": "bars-v1.json", "/days/2026-11-16": "day-v1.json", "/days": "days-v1.json", "/events": "day-events-v1.json",
  ]

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let fixture = Self.fixtures[url.path()]
    let body = try Data(contentsOf: fixturesDir.appending(path: fixture ?? "error-v1.json"))
    let status = fixture == nil ? ChartAnswers.unavailable : ChartAnswers.okStatus
    let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (body, response)
  }
}

/// The Chart tab while a day is replayed: it draws the replay's minute and nothing live, and Done
/// brings the period back.
@MainActor
@Suite(.container, .serialized) struct ChartReplayModelTests {
  static let address = URL(string: "http://chart.test")!
  static let symbol = "ABCD"

  init() {
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: ReplayDayStub())
    }
  }

  @Test("A replay draws its minute; Done brings the chosen period back")
  func opensAndEnds() async throws {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.choose(period: .week)
    await chart.playDay(try WireDate("2026-11-16"), from: Self.address)
    #expect(chart.replay.isOpen && chart.period?.isMinutes == true)
    let shown = try #require(chart.replay.frame?.bars)
    let candles = chart.series?.candles.count
    #expect(candles == ChartSeries(bars: shown, timeframe: chart.timeframe).candles.count)
    #expect(chart.replaySlots != nil && chart.quote == nil && !chart.isToday && !chart.takesLiveMinutes)
    await chart.endReplay(nil)
    #expect(!chart.replay.isOpen && chart.period == .week && chart.replaySlots == nil && chart.holding == nil)
  }

  @Test("Another symbol goes on with the same day")
  func symbolKeepsTheDay() async throws {
    let day = try WireDate("2026-11-16")
    let chart = ChartModel()
    chart.symbol = Self.symbol
    await chart.playDay(day, from: Self.address)
    await chart.show(symbol: "WXYZ", from: Self.address)
    #expect(chart.replay.day == day && chart.replay.symbol == "WXYZ")
  }

  @Test("Opening the replay closes the drawing tool; the drawings stay with the symbol")
  func oneToolAtATime() async throws {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.drawings.open()
    #expect(chart.drawings.isOpen && chart.drawings.symbol == Self.symbol)
    await chart.playDay(try WireDate("2026-11-16"), from: Self.address)
    #expect(!chart.drawings.isOpen && chart.drawings.symbol == Self.symbol)
  }

  @Test("The second chart stands on the first one's day with its own minutes; the replay closes it")
  func secondChart() async throws {
    let chart = ChartModel()
    await chart.load(Self.address, preferring: Self.symbol)
    chart.openSecond()
    let second = try #require(chart.second)
    #expect(second.period?.isMinutes == true && second.period != chart.period)
    await second.stand(beside: chart, from: Self.address)
    #expect(second.symbol == chart.symbol && second.selectedDay == chart.selectedDay && second.drawnSeries != nil)
    #expect(second.phase == chart.phase)
    await chart.playDay(try WireDate("2026-11-16"), from: Self.address)
    #expect(chart.second == nil)
  }

  @Test("Opening the second chart closes the drawing tool")
  func secondChartClosesDrawing() {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.drawings.open()
    chart.openSecond()
    #expect(chart.second != nil && !chart.drawings.isOpen)
  }
}

/// The Chart tab's row of symbols, drawn in a window: which part of it is on screen.
@MainActor
@Suite(.serialized) struct SymbolRowTests {
  @MainActor @Observable final class Day {
    var symbols = (0..<30).map { "S\($0)" }
    var chosen: String? = "S15"
    var offScreen = false
  }

  private struct Row: View {
    let day: Day

    var body: some View {
      SymbolRow(symbols: day.symbols, chosen: day.chosen, range: .oneDay, offScreen: day.offScreen) { symbol in
        Text(verbatim: symbol).frame(width: SymbolRowTests.chip, height: SymbolRowTests.chip)
      }
      .folded(day.offScreen)
      .frame(maxHeight: .infinity, alignment: .top)
      .ignoresSafeArea()
    }
  }

  /// A chip's width and height, and the window upright and sideways, in points.
  static let chip: CGFloat = 60
  static let upright = CGSize(width: 390, height: 844)
  static let sideways = CGSize(width: 844, height: 390)

  @Test("The chosen chip is in view when the row opens, and again after the whole-screen chart")
  func chosenAfterTurn() async throws {
    let day = Day()
    let window = try open(day)
    defer { window.isHidden = true }
    #expect(await settles(window) { shows(15, in: $0) })
    day.offScreen = true
    window.frame.size = Self.sideways
    #expect(await settles(window) { $0.bounds.width == Self.sideways.width && $0.bounds.height == 0 })
    day.offScreen = false
    window.frame.size = Self.upright
    #expect(await settles(window) {
      $0.bounds.width == Self.upright.width && $0.bounds.height >= Self.chip && shows(15, in: $0)
    })
  }

  @Test("A day without the chosen symbol shows its row from the first chip")
  func dayWithoutTheSymbol() async throws {
    let day = Day()
    let window = try open(day)
    defer { window.isHidden = true }
    #expect(await settles(window) { shows(15, in: $0) })
    day.symbols = (0..<10).map { "R\($0)" }
    // The new row is there once it is shorter than the place of the old one's chosen chip.
    #expect(await settles(window) { $0.contentSize.width < Self.start(of: 15) })
    _ = await settles(window) { $0.contentOffset.x == 0 }
    let row = try #require(scrollView(in: window))
    #expect(row.contentOffset.x == 0)
  }

  private static func start(of index: Int) -> CGFloat { CGFloat(index) * (chip + Tokens.Space.s) }

  private func open(_ day: Day) throws -> UIWindow {
    let scene = try #require(UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: Self.upright)
    window.rootViewController = UIHostingController(rootView: Row(day: day))
    window.isHidden = false
    return window
  }

  /// Whether the whole chip at `index` is on screen.
  private func shows(_ index: Int, in row: UIScrollView) -> Bool {
    let start = Self.start(of: index)
    return row.contentOffset.x <= start && start + Self.chip <= row.contentOffset.x + row.bounds.width
  }

  /// Waits until the row in `window` is as `state` says, two seconds at most.
  private func settles(_ window: UIWindow, _ state: (UIScrollView) -> Bool) async -> Bool {
    for _ in 0..<100 {
      window.layoutIfNeeded()
      if let row = scrollView(in: window), state(row) { return true }
      try? await Task.sleep(for: .milliseconds(20))
    }
    return false
  }

  private func scrollView(in view: UIView) -> UIScrollView? {
    (view as? UIScrollView) ?? view.subviews.lazy.compactMap { scrollView(in: $0) }.first
  }
}
