import Foundation
import Observation
import SwiftUI
import Synchronization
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

  @Test("Opening the replay closes the drawing tool and the comparison; the drawings stay with the symbol")
  func oneToolAtATime() async throws {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.drawings.open()
    chart.comparison.toggle("WXYZ")
    #expect(chart.drawings.isOpen && chart.drawings.symbol == Self.symbol && chart.comparison.isOpen)
    await chart.playDay(try WireDate("2026-11-16"), from: Self.address)
    #expect(!chart.drawings.isOpen && chart.drawings.symbol == Self.symbol && !chart.comparison.isOpen)
  }

  @Test("A compared symbol the chart turns to is not compared any more")
  func comparedSymbolShown() {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    for other in ["WXYZ", "EFGH"] { chart.comparison.toggle(other) }
    chart.symbol = "WXYZ"
    #expect(chart.comparison.picks.map(\.symbol) == ["EFGH"])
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

  @Test("A second chart opened again shows no crosshair of the one before")
  func secondChartOpenedAgain() async throws {
    let chart = ChartModel()
    await chart.load(Self.address, preferring: Self.symbol)
    let candles = chart.times.realCandles, minute = try #require(candles.first)
    chart.openSecond()
    chart.link.point(minute.start, in: .first)
    #expect(chart.link.index(in: candles, chart.timeframe, of: .second) == 0)
    chart.closeSecond()
    chart.openSecond()
    #expect(chart.link.index(in: candles, chart.timeframe, of: .second) == nil)
  }
}

/// Answers as `ReplayDayStub`, with GET /bars and GET /chart for the symbol, range and interval asked for,
/// but fails the reads of the `refused` paths.
private final class CutStub: APITransport {
  /// Every path the chart reads.
  static let all: Set<String> = ["/days", "/days/2026-11-16", "/bars", "/chart"]
  let refused = Mutex<Set<String>>([])
  /// Reads of the days list that were answered.
  let answered = Mutex(0)
  /// Runs once while the next read of its path is held.
  let meanwhile = Mutex<(path: String, run: @Sendable () async -> Void)?>(nil)

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url), path = url.path()
    let held = meanwhile.withLock { next in
      guard next?.path == path else { return nil as (@Sendable () async -> Void)? }
      defer { next = nil }
      return next?.run
    }
    await held?()
    if refused.withLock({ $0.contains(path) }) { throw URLError(.timedOut) }
    if path == "/days" { answered.withLock { $0 += 1 } }
    guard let name = ["/chart": "chart-v1.json", "/bars": "bars-v1.json"][path] else {
      return try await ReplayDayStub().response(to: request)
    }
    let fixture = try Data(contentsOf: fixturesDir.appending(path: name))
    var body = try #require(try JSONSerialization.jsonObject(with: fixture) as? [String: Any])
    for item in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    where ["symbol", "range", "interval"].contains(item.name) { body[item.name] = item.value }
    let response = try #require(HTTPURLResponse(url: url, statusCode: ChartAnswers.okStatus, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (try JSONSerialization.data(withJSONObject: body), response)
  }
}

/// The Chart tab reads its days again on every visit: a read that fails takes nothing off the screen.
@MainActor
@Suite(.container, .serialized) struct ChartRereadTests {
  static let address = URL(string: "http://chart.test")!
  static let other = URL(string: "http://other.test")!
  static let symbol = "ABCD"
  static let picked = "WXYZ"
  private let link = CutStub()

  init() {
    Container.shared.apiClient.register { [link] endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: link)
    }
  }

  private func refuse(_ paths: Set<String>) { link.refused.withLock { $0 = paths } }

  /// A chart read once, with the link cut after it.
  private func shownThenCut() async throws -> ChartModel {
    let chart = ChartModel()
    await chart.load(Self.address, preferring: Self.symbol)
    try #require(chart.phase == .loaded && chart.drawnSeries != nil)
    refuse(CutStub.all)
    return chart
  }

  private func saysFailure(_ chart: ChartModel) -> Bool {
    if case .failed = chart.phase { true } else { false }
  }

  @Test("A failed read again keeps the shown chart, and is made up for once the link is back")
  func keepsTheChart() async throws {
    let chart = try await shownThenCut()
    let shown = chart.drawnCandles
    for asked in [Self.symbol, nil] {
      await chart.load(Self.address, preferring: asked)
      #expect(chart.phase == .loaded && chart.drawnCandles == shown && chart.symbol == Self.symbol)
    }
    refuse([])
    let before = link.answered.withLock { $0 }
    await chart.recover(Self.address)
    #expect(chart.phase == .loaded && link.answered.withLock { $0 } == before + 1)
    // Made up for: the next return of the link reads nothing more.
    await chart.recover(Self.address)
    #expect(link.answered.withLock { $0 } == before + 1)
  }

  @Test("A symbol picked while the days are read stays, whether the read fails or answers late")
  func symbolPickedMeanwhile() async throws {
    let chart = try await shownThenCut()
    for refused in [["/days"], []] as [Set<String>] {
      refuse([])
      await chart.show(symbol: Self.symbol, from: Self.address)
      refuse(refused)
      link.meanwhile.withLock { $0 = ("/days", { await chart.show(symbol: Self.picked, from: Self.address) }) }
      await chart.load(Self.address, preferring: Self.symbol)
      #expect(chart.phase == .loaded && chart.symbol == Self.picked)
    }
  }

  @Test("A symbol picked while the asked one's bars are read keeps its chart when they fail")
  func symbolPickedDuringTheBars() async throws {
    let chart = ChartModel(), link = self.link
    await chart.load(Self.address, preferring: Self.symbol)
    link.meanwhile.withLock {
      $0 = ("/bars", {
        await chart.show(symbol: Self.symbol, from: Self.address)
        link.refused.withLock { $0 = ["/bars"] }
      })
    }
    await chart.load(Self.address, preferring: Self.picked)
    #expect(link.meanwhile.withLock { $0 == nil })
    #expect(chart.phase == .loaded && chart.symbol == Self.symbol && chart.drawnSeries != nil)
  }

  @Test("Bars read again meanwhile keep the chart when the first read of them fails")
  func barsReadMeanwhile() async throws {
    let chart = ChartModel(), link = self.link
    link.meanwhile.withLock {
      $0 = ("/bars", {
        await chart.reloadBars(Self.address)
        link.refused.withLock { $0 = ["/bars"] }
      })
    }
    await chart.load(Self.address, preferring: Self.symbol)
    #expect(link.meanwhile.withLock { $0 == nil })
    #expect(chart.phase == .loaded && chart.drawnSeries != nil)
  }

  @Test("After a replay ended in a longer period, a symbol picked in it has its minutes, or says why not",
    arguments: [false, true])
  func minutesAfterTheReplay(refused: Bool) async throws {
    let chart = ChartModel()
    await chart.load(Self.address, preferring: Self.symbol)
    chart.choose(period: .week)
    await chart.playDay(try WireDate("2026-11-16"), from: Self.address)
    await chart.show(symbol: Self.picked, from: Self.address)
    try #require(!chart.holdsDayBars)
    if refused { refuse(["/bars"]) }
    await chart.endReplay(Self.address)
    #expect(chart.period == .week && chart.symbol == Self.picked)
    chart.choose(period: .minutes(.m1))
    #expect((chart.barsFailure != nil) == refused && (chart.drawnSeries == nil) == refused)
    guard refused else { return }
    // Back in the longer period, the link's return reads the day's candles all the same.
    chart.choose(period: .week)
    refuse([])
    await chart.recover(Self.address)
    chart.choose(period: .minutes(.m1))
    #expect(chart.barsFailure == nil && chart.drawnSeries != nil)
  }

  @Test("Minutes chosen while a recorded day's bars are read draw them")
  func minutesDuringTheBars() async throws {
    let chart = ChartModel()
    await chart.load(Self.address, preferring: Self.symbol)
    chart.choose(period: .week)
    await chart.playDay(try WireDate("2026-11-16"), from: Self.address)
    await chart.show(symbol: Self.picked, from: Self.address)
    link.meanwhile.withLock { $0 = ("/bars", { await chart.choose(period: .minutes(.m1)) }) }
    await chart.endReplay(Self.address)
    #expect(chart.period == .minutes(.m1) && chart.symbol == Self.picked && chart.drawnSeries != nil)
  }

  @Test("The asked symbol picked again keeps the board while its own read runs, when the first one fails")
  func symbolPickedAgain() async throws {
    let chart = ChartModel(), link = self.link
    await chart.load(Self.address, preferring: Self.symbol)
    // Each stream ends once its moment has come.
    let start = AsyncStream.makeStream(of: Void.self), held = AsyncStream.makeStream(of: Void.self)
    let answer = AsyncStream.makeStream(of: Void.self)
    let again = Task {
      for await _ in start.stream {}
      await chart.show(symbol: Self.picked, from: Self.address)
    }
    link.meanwhile.withLock {
      $0 = ("/bars", {
        await chart.show(symbol: Self.symbol, from: Self.address)
        link.meanwhile.withLock {
          $0 = ("/bars", {
            held.continuation.finish()
            for await _ in answer.stream {}
          })
        }
        start.continuation.finish()
        for await _ in held.stream {}
        link.refused.withLock { $0 = ["/bars"] }
      })
    }
    await chart.load(Self.address, preferring: Self.picked)
    #expect(chart.phase == .loaded && chart.symbol == Self.picked)
    refuse([])
    answer.continuation.finish()
    await again.value
    #expect(chart.phase == .loaded && chart.drawnSeries != nil)
  }

  @Test("A symbol picked in a replay has nothing of the day to keep: the failed read is said")
  func symbolPickedInTheReplay() async throws {
    let chart = ChartModel()
    await chart.load(Self.address, preferring: Self.symbol)
    await chart.playDay(try WireDate("2026-11-16"), from: Self.address)
    await chart.show(symbol: Self.picked, from: Self.address)
    refuse(CutStub.all)
    await chart.load(Self.address, preferring: Self.picked)
    #expect(chart.symbol == Self.picked && saysFailure(chart))
  }

  @Test("A period picked while the failing read runs keeps the board; the link's return reads its candles")
  func periodPickedMeanwhile() async throws {
    let chart = try await shownThenCut()
    link.meanwhile.withLock { $0 = ("/days", { await chart.choose(period: .week) }) }
    await chart.load(Self.address, preferring: Self.symbol)
    #expect(chart.phase == .loaded && chart.drawnSeries == nil)
    await chart.loadRange(Self.address)
    #expect(chart.rangeFailure != nil)
    refuse([])
    await chart.recover(Self.address)
    #expect(chart.period == .week && chart.rangeFailure == nil && chart.drawnSeries != nil)
  }

  @Test("Another symbol, another bot or a first read that fails says so")
  func saysTheFailure() async throws {
    for (address, symbol) in [(Self.address, Self.picked), (Self.other, Self.symbol)] {
      refuse([])
      let chart = try await shownThenCut()
      await chart.load(address, preferring: symbol)
      #expect(saysFailure(chart), "\(symbol) at \(address)")
    }
    let first = ChartModel()
    await first.load(Self.address, preferring: Self.symbol)
    #expect(saysFailure(first))
  }

  @Test("The app's shown day changed since: the old day never stays without a word")
  func shownDayChanged() async throws {
    let chart = try await shownThenCut()
    let app = Container.shared.appModel()
    app.selectedDay = try WireDate("2026-11-13")
    defer { app.selectedDay = nil }
    await chart.load(Self.address, preferring: Self.symbol)
    #expect(saysFailure(chart))
  }

  @Test("A day read halfway from another bot never stays as the first one's")
  func otherBotHalfRead() async throws {
    let chart = try await shownThenCut()
    refuse(["/bars"])
    await chart.load(Self.other, preferring: Self.symbol)
    refuse(CutStub.all)
    await chart.load(Self.address, preferring: Self.symbol)
    #expect(saysFailure(chart))
  }
}

/// Two charts one over the other on an upright iPhone.
@MainActor
@Suite struct StackedChartsTests {
  private static func height(_ text: DynamicTypeSize) -> CGFloat {
    height(of: Color.clear.stackedHeight(true), text)
  }

  private static func height(of view: some View, _ text: DynamicTypeSize) -> CGFloat {
    UIHostingController(rootView: view.environment(\.dynamicTypeSize, text))
      .sizeThatFits(in: CGSize(width: DrawingBarFitTests.room, height: .greatestFiniteMagnitude)).height
  }

  @Test("Each grows with its labels, and no further than they do")
  func height() {
    let usual = Self.height(.large), largest = Self.height(CandleChart.largestText)
    #expect(usual == Tokens.TwoCharts.stacked && largest > usual)
    #expect(Self.height(.accessibility5) == largest)
  }

  @Test("What stands in a single chart's place keeps growing with the text")
  func single() {
    let state = Text(verbatim: "0").font(.body)
    let grown = Self.height(of: state, .accessibility5)
    #expect(grown > Self.height(of: state, CandleChart.largestText))
    #expect(Self.height(of: state.stackedHeight(false), .accessibility5) == grown)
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
