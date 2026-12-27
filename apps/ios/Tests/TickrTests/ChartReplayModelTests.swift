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

/// The bar of the drawing tool stands in the period row's place: were it taller than the row, the chart
/// would jump when the tool opens.
@MainActor
@Suite struct DrawingBarFitTests {
  /// The narrowest iPhone's width less the page's insets on both sides, in points.
  static let room: CGFloat = 375 - 2 * Tokens.Space.l

  /// The bar as it opens, with nothing chosen, and with a selected drawing.
  private static func boards() throws -> [DrawingBoard] {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let candle = Candle(start: start, end: start.addingTimeInterval(60), open: 45, high: 60, low: 40, close: 55, volume: 1)
    let plane = try #require(ChartPlane(candles: [candle], origin: 10, step: 20, prices: 0...100,
      size: CGSize(width: 200, height: 100)))
    var idle = DrawingBoard(), selected = DrawingBoard()
    idle.choose(.trend)
    selected.choose(.level)
    _ = selected.touch(CGPoint(x: 10, y: 10), on: plane)
    selected.release(on: plane)
    #expect(idle.tool == nil && selected.selected != nil)
    return [DrawingBoard(), idle, selected]
  }

  private static func size(_ board: DrawingBoard, _ text: DynamicTypeSize) -> CGSize {
    let bar = DrawingBar(board: .constant(board), wide: false) {}
      .environment(\.dynamicTypeSize, text)
      .environment(\.locale, Locale(identifier: "es_US"))
    return UIHostingController(rootView: bar).sizeThatFits(in: CGSize(width: room, height: .greatestFiniteMagnitude))
  }

  @Test("The bar is no taller than the period row's chips")
  func height() throws {
    let period = Button {} label: { Text(verbatim: "5m") }
      .buttonStyle(.chip(selected: true))
      .environment(\.dynamicTypeSize, .large)
    let row = UIHostingController(rootView: period)
      .sizeThatFits(in: CGSize(width: Self.room, height: .greatestFiniteMagnitude)).height
    for board in try Self.boards() {
      let height = Self.size(board, .large).height
      #expect(height <= row)
    }
  }

  @Test("At the largest text the bar wraps instead of running off the screen")
  func largestText() throws {
    for board in try Self.boards() { #expect(Self.size(board, .accessibility5).width <= Self.room) }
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

/// A chart whose zoom changes at once, drawn in a window: which stretch it really draws.
@MainActor
@Suite(.serialized) struct ChartZoomTests {
  @MainActor @Observable final class Zoom {
    var viewport = ChartViewport()
    var replaySlots: Int?
  }

  private struct Host: View {
    @Bindable var zoom: Zoom
    let series: ChartSeries
    let drawings: DrawingSession

    var body: some View {
      CandleChart(series: series, times: ChartTimes(real: series, drawn: series, range: .oneDay),
        studies: CandleStudies(candles: series.candles), readoutShapes: ReadoutShapes(series.candles),
        atr: [], trades: [], position: nil, events: [], lines: CandleChart.Lines(), viewport: $zoom.viewport,
        replaySlots: zoom.replaySlots, drawings: drawings)
    }
  }

  static let size = CGSize(width: 390, height: 844)
  /// Minutes of the day played.
  static let minutes = 240
  static let poll = Duration.milliseconds(50)
  /// Looks until a state is given up, about ten seconds.
  static let polls = 200
  /// How far from its place the newest candle's right side may stand, in points.
  static let slack = 2.0

  private static func series() throws -> ChartSeries {
    let bars = (0..<minutes).map { minute in
      let start = String(format: "2026-11-16T%02d:%02d:00.000Z", 15 + minute / 60, minute % 60)
      let price = minute.isMultiple(of: 2) ? 10 : 11
      return """
        {"start": "\(start)", "open": "\(price)", "high": "12", "low": "9", "close": "\(price)", "volume": "100"}
        """
    }
    let day = try Wire.decoder().decode([BarV1].self, from: Data("[\(bars.joined(separator: ","))]".utf8))
    return ChartSeries(bars: day, timeframe: .m1)
  }

  /// How far the newest candle's right side stands from where the window shown puts it, in points.
  private static func off(_ series: ChartSeries, _ zoom: Zoom, _ drawings: DrawingSession) -> Double? {
    guard let plane = drawings.plane, let last = series.candles.last,
      let end = plane.point(.init(time: last.start, price: last.close)) else { return nil }
    let step = Double(plane.size.width) / zoom.viewport.visible
    let place = last.end.timeIntervalSince(zoom.viewport.scroll) / series.timeframe.seconds * step
    return abs(Double(end.x) + step / 2 - place)
  }

  @Test("A replay opened on the day shown, and its end, draw the stretch they went to")
  func replay() async throws {
    let zoom = Zoom(), series = try Self.series(), drawings = DrawingSession()
    let scene = try #require(UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.frame = CGRect(origin: .zero, size: Self.size)
    window.rootViewController = UIHostingController(rootView: Host(zoom: zoom, series: series, drawings: drawings))
    window.isHidden = false
    defer { window.isHidden = true }
    #expect(await settles { zoom.viewport.isFitted && Self.isPlaced(series, zoom, drawings) })
    zoom.replaySlots = Self.minutes * 2
    #expect(await settles { !zoom.viewport.isFitted && Self.isPlaced(series, zoom, drawings) })
    zoom.replaySlots = nil
    #expect(await settles { zoom.viewport.isFitted && Self.isPlaced(series, zoom, drawings) })
  }

  private static func isPlaced(_ series: ChartSeries, _ zoom: Zoom, _ drawings: DrawingSession) -> Bool {
    off(series, zoom, drawings).map { $0 < slack } ?? false
  }

  private func settles(_ state: () -> Bool) async -> Bool {
    for _ in 0..<Self.polls {
      // A redraw may follow the state seen first: it must still hold after an ease.
      if state() {
        try? await Task.sleep(for: .seconds(Tokens.Motion.quickSeconds * 2))
        if state() { return true }
      }
      try? await Task.sleep(for: Self.poll)
    }
    return false
  }
}
