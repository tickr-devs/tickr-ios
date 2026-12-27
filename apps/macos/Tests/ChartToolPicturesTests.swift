import AppKit
import SwiftUI
import Testing
import TickrDesign
@testable import TickrKit
@testable import TickrScreens

/// Local check of the Mac chart's tools: pictures drawn offscreen against the check server.
@MainActor
@Suite(.serialized)
struct ChartToolPicturesTests {
  @Test func pictures() async throws {
    guard let path = ProcessInfo.processInfo.environment["TICKR_TOOL_PICTURES"] else { return }
    for (name, appearance) in [("dark", NSAppearance.Name.darkAqua), ("light", .aqua)] {
      let folder = URL(fileURLWithPath: path, isDirectory: true).appending(path: name)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      NSApplication.shared.appearance = NSAppearance(named: appearance)
      try await draw(folder)
    }
  }

  private func draw(_ folder: URL) async throws {
    let model = AppModel(baseURL: try #require(URL(string: "http://127.0.0.1:8791/ok")))
    model.openingPlayed = true
    Container.shared.appModel.register { model }
    model.start()
    defer { model.stop() }
    let chart = Container.shared.chartModel()
    let second = Container.shared.secondChart()
    chart.replay.close()
    chart.comparison.close()
    second.close()
    model.section = .chart
    let size = CGSize(width: 1280, height: 860)
    let window = NSWindow(contentRect: CGRect(origin: CGPoint(x: -20000, y: -20000), size: size),
      styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    window.toolbarStyle = .unifiedCompact
    window.contentViewController = NSHostingController(rootView: RootView()
      .environment(model).environment(chart).tint(Palette.info)
      .frame(minWidth: size.width, maxWidth: .infinity, minHeight: size.height, maxHeight: .infinity))
    window.setFrame(CGRect(origin: CGPoint(x: -20000, y: -20000), size: size), display: true)
    defer {
      window.contentViewController = nil
      window.close()
    }
    for _ in 0..<60 where chart.drawings.plane == nil { try await Task.sleep(for: .seconds(1)) }
    try await Task.sleep(for: .seconds(4))
    try shot(window, folder, "m01-usual")
    func key(_ character: String, _ code: UInt16) {
      if let press = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: character, charactersIgnoringModifiers: character,
        isARepeat: false, keyCode: code) { print("zoom key taken:", window.performKeyEquivalent(with: press)) }
    }
    key("=", 24)
    let began = ContinuousClock.now
    for index in 0..<10 {
      print("ease", index, ContinuousClock.now - began)
      try shot(window, folder, "e\(index)")
      try await Task.sleep(for: .milliseconds(60))
    }
    for _ in 0..<3 { key("=", 24); try await Task.sleep(for: .seconds(1)) }
    try shot(window, folder, "m01b-zoomed")
    key("0", 29)
    try await Task.sleep(for: .seconds(2))
    let symbol = try #require(chart.drawings.symbol)

    chart.drawings.open()
    let candles = (chart.drawings.plane?.candles ?? []).map { ($0.start, $0.close) }
    if candles.count > 40 {
      let first = candles[candles.count / 4], last = candles[candles.count * 3 / 4]
      let high = candles.map(\.1).max() ?? 0, low = candles.map(\.1).min() ?? 0
      func anchor(_ date: Date, _ share: Double) -> ChartDrawing.Anchor { .init(time: date, price: low + (high - low) * share) }
      var sheet = DrawingBoard.Sheet()
      sheet.minutes = [
        ChartDrawing(kind: .trend, ink: .cyan, start: anchor(first.0, 0.2), end: anchor(last.0, 0.8)),
        ChartDrawing(kind: .level, ink: .amber, start: anchor(first.0, 0.6), end: anchor(first.0, 0.6)),
        ChartDrawing(kind: .fibonacci, ink: .violet, start: anchor(last.0, 0.1), end: anchor(candles[candles.count - 5].0, 0.9)),
      ]
      chart.drawings.board = DrawingBoard(sheet)
    }
    try await Task.sleep(for: .seconds(2))
    #expect(candles.count > 40)
    try shot(window, folder, "m02-drawing")
    chart.drawings.close()

    let others = (model.todayDocument?.barSymbols ?? []) + model.positionSymbols
    for other in Set(others).subtracting([symbol]).sorted().prefix(2) { chart.comparison.toggle(other) }
    try await Task.sleep(for: .seconds(4))
    try shot(window, folder, "m03-comparison")
    for _ in 0..<7 { key("=", 24); try await Task.sleep(for: .seconds(1)) }
    try shot(window, folder, "m03b-comparison-near")
    key("0", 29)
    chart.comparison.close()
    chart.drawings.board = DrawingBoard()
    let long = ComparisonSession()
    let many = (10..<40).map { "SYM\($0)" }
    for other in many.suffix(3) { long.toggle(other) }
    let panel = NSWindow(contentRect: CGRect(x: -20000, y: -20000, width: 360, height: 420), styleMask: [.titled],
      backing: .buffered, defer: false)
    panel.isReleasedWhenClosed = false
    panel.contentViewController = NSHostingController(rootView: ComparisonPanel(session: long, symbols: many, shown: nil,
      popover: true, close: {}, back: (label: ComparisonWords.title, action: {}))
      .environment(\.locale, Locale(identifier: "es")))
    try await Task.sleep(for: .seconds(2))
    try shot(panel, folder, "m04-panel-es")
    panel.contentViewController = nil
    panel.close()

    second.close()

    let day = try #require(ReplaySession.days(model.days, today: model.today).first)
    await chart.replay.open(symbol, day: day.day, from: Container.shared.apiClient(model.endpoint))
    try await Task.sleep(for: .seconds(4))
    try shot(window, folder, "m05-replay")
    chart.replay.close()
  }

  private func shot(_ window: NSWindow, _ folder: URL, _ name: String) throws {
    let drawn = try #require(window.contentView?.superview ?? window.contentView)
    let bitmap = try #require(drawn.bitmapImageRepForCachingDisplay(in: drawn.bounds))
    drawn.cacheDisplay(in: drawn.bounds, to: bitmap)
    try #require(bitmap.representation(using: .png, properties: [:])).write(to: folder.appending(path: "\(name).png"))
  }
}
