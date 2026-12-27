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
    func key(_ character: String, _ code: UInt16) {
      if let press = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.command], timestamp: 0,
        windowNumber: window.windowNumber, context: nil, characters: character, charactersIgnoringModifiers: character,
        isARepeat: false, keyCode: code) { print("zoom key taken:", window.performKeyEquivalent(with: press)) }
    }
    func say(_ name: String) {
      guard let plane = chart.drawings.plane, let last = plane.candles.last,
        let at = plane.point(.init(time: last.start, price: last.close)) else { return print("MEASURE app", name, "none") }
      print("MEASURE app", name, "candles", plane.candles.count, "newest at", at.x, "of", plane.size.width)
    }
    say("whole")
    for press in 0..<4 {
      key("=", 24)
      try await Task.sleep(for: .seconds(1))
      say("press \(press)")
      try shot(window, folder, "z\(press)")
    }
    try await Task.sleep(for: .seconds(3))
    say("later")
    try shot(window, folder, "z-later")
  }

  private func shot(_ window: NSWindow, _ folder: URL, _ name: String) throws {
    let drawn = try #require(window.contentView?.superview ?? window.contentView)
    let bitmap = try #require(drawn.bitmapImageRepForCachingDisplay(in: drawn.bounds))
    drawn.cacheDisplay(in: drawn.bounds, to: bitmap)
    try #require(bitmap.representation(using: .png, properties: [:])).write(to: folder.appending(path: "\(name).png"))
  }
}
