// TEMPORARY, never committed (rules-check): the Settings window's "Trading rules" page on `tickr demo`, drawn offscreen.
import AppKit
import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

@MainActor @Suite(.serialized) struct ZZRulesPageTests {
  @Test func page() async throws {
    guard let out = ProcessInfo.processInfo.environment["RULES_PAGE_OUT"] else { return }
    let language = ProcessInfo.processInfo.environment["RULES_PAGE_LANG"] ?? "en"
    UserDefaults.standard.setVolatileDomain(["AppleLanguages": [language], "AppleLocale": language], forName: UserDefaults.argumentDomain)
    let model = AppModel(baseURL: try #require(URL(string: "http://127.0.0.1:8786")))
    model.openingPlayed = true
    model.start()
    defer { model.stop() }
    for _ in 0..<300 where model.status == nil || model.account == nil { try await Task.sleep(for: .milliseconds(100)) }
    await model.refreshTradingRules()
    #expect(model.tradingRules.served && model.tradingRules.rules != nil)
    for (look, name) in [language == "es" ? ("dark", NSAppearance.Name.darkAqua) : ("light", .aqua)] {
      NSApplication.shared.appearance = NSAppearance(named: name)
      for (kind, height) in [("window", SettingsView.height), ("tall", CGFloat(1300))] {
        let frame = CGRect(x: -20000, y: -20000, width: SettingsView.width, height: height)
        let window = NSWindow(contentRect: frame, styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = kind == "window" ? AnyView(SettingsView(tab: .trading))
          : AnyView(SettingsPages(tab: .constant(.trading), demoDay: .constant(false), tourLeft: {}).background(Palette.background))
        window.contentViewController = NSHostingController(rootView: view.environment(model).tint(Palette.info))
        window.setFrame(frame, display: true); try await Task.sleep(for: .seconds(4)); window.setFrame(frame, display: true)
        let drawn = try #require(window.contentView?.superview ?? window.contentView)
        let bitmap = try #require(drawn.bitmapImageRepForCachingDisplay(in: drawn.bounds))
        drawn.cacheDisplay(in: drawn.bounds, to: bitmap)
        try #require(bitmap.representation(using: .png, properties: [:])).write(to: URL(fileURLWithPath: "\(out)/\(language)-\(look)-\(kind).png"))
        window.contentViewController = nil; window.close()
      }
    }
  }
}
