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
    /// The window a chart is drawn at from its first drawing, whatever it asks for as it opens.
    var held: ChartViewport?

    var shown: ChartViewport {
      get { held ?? viewport }
      set { viewport = newValue }
    }
  }

  private struct Host: View {
    @Bindable var zoom: Zoom
    let series: ChartSeries
    let today: SessionSpan
    let drawings: DrawingSession

    var body: some View {
      CandleChart(series: series, times: ChartTimes(real: series, drawn: series, range: .oneDay, today: today),
        studies: CandleStudies(candles: series.candles), readoutShapes: ReadoutShapes(series.candles),
        atr: [], trades: [], position: nil, events: [], lines: CandleChart.Lines(), viewport: $zoom.shown,
        replaySlots: zoom.replaySlots, drawings: drawings)
    }
  }

  static let size = CGSize(width: 390, height: 844)
  /// Minutes of the day with a candle.
  static let minutes = 240
  /// Candles a fast pinch leaves on screen, and the share of the screen its fingers stood at.
  static let pinched = 20.0
  static let poll = Duration.milliseconds(50)
  /// Looks until the chart's first drawing is given up, about ten seconds.
  static let polls = 200
  /// How long a change settles: longer than its ease and the redraw after it.
  static let settles = Duration.seconds(Tokens.Motion.quickSeconds * 2)
  /// Looks at a slow machine's last redraw before the drawing counts as wrong.
  static let looks = 10
  /// Share of the picture that may differ between two drawings of one stretch.
  static let sameShare = 0.01
  /// Share of the picture that another stretch changes at least.
  static let otherShare = 0.03
  /// Difference of a colour channel, of 255, from which a pixel differs.
  static let channelStep = 24
  /// Bytes of a pixel in the pictures compared: red, green, blue, alpha.
  static let channels = 4
  static let channelBits = 8

  private static func series() throws -> ChartSeries {
    let bars = (0..<minutes).map { minute in
      let start = String(format: "2026-11-16T%02d:%02d:00.000Z", 15 + minute / 60, minute % 60)
      // Every stretch of the day looks different.
      let price = 20 + minute * 37 % 41
      return """
        {"start": "\(start)", "open": "\(price)", "high": "\(price + 2)", "low": "\(price - 2)",
        "close": "\(price + 1)", "volume": "100"}
        """
    }
    let day = try Wire.decoder().decode([BarV1].self, from: Data("[\(bars.joined(separator: ","))]".utf8))
    return ChartSeries(bars: day, timeframe: .m1)
  }

  /// The day goes on after its candles: its rest is kept empty, so the newest candle is not where the
  /// chart ends.
  private static func today() throws -> SessionSpan {
    let json = """
      {"day": "2026-11-16", "regular_open": "2026-11-16T14:30:00.000Z",
       "last_entry_at": "2026-11-16T20:30:00.000Z", "flatten_at": "2026-11-16T20:50:00.000Z",
       "regular_close": "2026-11-16T21:00:00.000Z", "premarket_open": "2026-11-16T09:00:00.000Z",
       "extended_close": "2026-11-17T01:00:00.000Z"}
      """
    return SessionSpan(try Wire.decoder().decode(SessionTimesV1.self, from: Data(json.utf8)))
  }

  private static func window(_ zoom: Zoom, _ series: ChartSeries) async throws -> UIWindow {
    let scene = try #require(UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene), drawings = DrawingSession()
    window.frame = CGRect(origin: .zero, size: size)
    window.rootViewController = UIHostingController(rootView: Host(zoom: zoom, series: series, today: try today(),
      drawings: drawings))
    window.isHidden = false
    for _ in 0..<polls where drawings.plane == nil { try await Task.sleep(for: poll) }
    try #require(drawings.plane != nil)
    try await Task.sleep(for: settles)
    return window
  }

  /// The window's pixels, one per point.
  private static func picture(_ window: UIWindow) throws -> [UInt8] {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let drawn = UIGraphicsImageRenderer(size: size, format: format).image { _ in
      window.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
    }
    let image = try #require(drawn.cgImage), space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    var pixels = [UInt8](repeating: 0, count: image.width * image.height * channels)
    try pixels.withUnsafeMutableBytes { bytes in
      let context = try #require(CGContext(data: bytes.baseAddress, width: image.width, height: image.height,
        bitsPerComponent: channelBits, bytesPerRow: image.width * channels, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
      context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    }
    return pixels
  }

  /// Share of the pixels that differ between two pictures.
  private static func difference(_ one: [UInt8], _ other: [UInt8]) throws -> Double {
    try #require(one.count == other.count)
    let differ = stride(from: 0, to: one.count, by: channels).count { pixel in
      (pixel..<(pixel + channels)).contains { abs(Int(one[$0]) - Int(other[$0])) > channelStep }
    }
    return Double(differ * channels) / Double(one.count)
  }

  /// How far `window` still is from `expected` once its change has settled.
  private static func settled(_ window: UIWindow, _ expected: [UInt8]) async throws -> Double {
    var differs = 1.0
    for _ in 0..<looks where differs > sameShare {
      try await Task.sleep(for: settles)
      differs = try difference(picture(window), expected)
    }
    return differs
  }

  /// A pinch reports each of its moves as a whole window, reckoned from where it began.
  @Test("A burst of zooms from the whole day looks as a chart opened at the last", arguments: [
    (1, 16, 0.3), (4, 16, 0.3), (12, 16, 0.3), (12, 33, 0.3), (4, 100, 0.3), (4, 16, 0.7), (12, 16, 0.7), (1, 16, 0.7),
  ])
  func burst(_ moves: Int, _ milliseconds: Int, _ anchor: Double) async throws {
    let series = try Self.series()
    let zoom = Zoom(), window = try await Self.window(zoom, series)
    defer { window.isHidden = true }
    let day = try Self.picture(window), whole = zoom.viewport
    try #require(whole.isFitted)
    var last = whole
    last.zoom(to: Self.pinched, keeping: anchor, series)

    let there = Zoom()
    there.held = last
    let opened = try await Self.window(there, series)
    let expected = try Self.picture(opened)
    opened.isHidden = true
    #expect(try Self.difference(day, expected) > Self.otherShare)

    for move in 1...moves {
      var viewport = whole
      let share = Double(move) / Double(moves)
      viewport.zoom(to: whole.visible * pow(Self.pinched / whole.visible, share), keeping: anchor, series)
      zoom.viewport = viewport
      try await Task.sleep(for: .milliseconds(milliseconds))
    }
    let differs = try await Self.settled(window, expected)
    print("MEASURE ios", moves, milliseconds, anchor, differs, zoom.viewport.scroll, last.scroll, zoom.viewport.visible)
    #expect(differs <= Self.sameShare)
  }

  @Test("A replay opened on the day shown, and its end, look as a chart opened there")
  func replay() async throws {
    let series = try Self.series(), slots = Self.minutes * 2
    let zoom = Zoom(), window = try await Self.window(zoom, series)
    defer { window.isHidden = true }
    let day = try Self.picture(window)

    let there = Zoom()
    there.replaySlots = slots
    let opened = try await Self.window(there, series)
    let replayed = try Self.picture(opened)
    opened.isHidden = true
    #expect(try Self.difference(day, replayed) > Self.otherShare)

    zoom.replaySlots = slots
    #expect(try await Self.settled(window, replayed) <= Self.sameShare)
    zoom.replaySlots = nil
    #expect(try await Self.settled(window, day) <= Self.sameShare)
  }
}
