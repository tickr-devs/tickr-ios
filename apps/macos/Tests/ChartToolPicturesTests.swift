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
    for (name, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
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
    chart.replay.close()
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
    for _ in 0..<4 {
      if let press = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: "=", charactersIgnoringModifiers: "=",
        isARepeat: false, keyCode: 24) { print("zoom key taken:", window.performKeyEquivalent(with: press)) }
      try await Task.sleep(for: .seconds(1))
    }
    try shot(window, folder, "m01b-zoomed")
    if let fit = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0,
      windowNumber: window.windowNumber, context: nil, characters: "0", charactersIgnoringModifiers: "0",
      isARepeat: false, keyCode: 29) { _ = window.performKeyEquivalent(with: fit) }
    try await Task.sleep(for: .seconds(1))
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
        ChartDrawing(kind: .level, ink: .orange, start: .init(time: last.0, price: candles[candles.count - 1].1),
          end: .init(time: last.0, price: candles[candles.count - 1].1)),
      ]
      chart.drawings.board = DrawingBoard(sheet)
    }
    try await Task.sleep(for: .seconds(2))
    #expect(candles.count > 40)
    try shot(window, folder, "m02-drawing")
    chart.drawings.board = DrawingBoard()
    chart.drawings.close()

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
