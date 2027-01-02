import XCTest

/// Pictures of the Mac's Backtest on made-up days; this branch is never merged.
final class BacktestFramesUITests: XCTestCase {
  override func setUpWithError() throws { continueAfterFailure = true }

  @MainActor func testLight() { walk("light", []) }
  @MainActor func testDark() { walk("dark", ["-frameLook", "dark"]) }

  @MainActor
  private func walk(_ look: String, _ more: [String]) {
    let app = XCUIApplication()
    app.launchArguments = TickrUITests.languageArguments + TickrUITests.developmentAddress + more
    app.launchEnvironment["TICKR_FIXTURES"] = "1"
    app.launch()
    let window = app.windows.firstMatch
    _ = window.waitForExistence(timeout: 20)
    sleep(3)
    for _ in 0..<3 where window.frame.width > 1280 || window.frame.minX < 0 {
      XCUIElement.perform(withKeyModifiers: .option) { window.buttons[XCUIIdentifierFullScreenWindow].click() }
      sleep(3)
    }
    func frame(_ name: String) {
      let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      picture.name = "\(look)-\(name)"
      picture.lifetime = .keepAlways
      add(picture)
    }
    func click(_ id: String, _ place: Int = 0) {
      let element = app.descendants(matching: .any)
        .matching(NSPredicate(format: "identifier == %@ OR label ==[c] %@ OR title ==[c] %@", id, id, id)).element(boundBy: place)
      guard element.waitForExistence(timeout: 10), element.isHittable else {
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "\(look)-tree-\(id).txt"
        tree.lifetime = .keepAlways
        add(tree)
        return XCTFail("no \(id)")
      }
      element.click()
      sleep(2)
    }
    click("sidebar-backtest")
    sleep(6)
    frame("1-day")
    click("backtest.chart.signal", 2)
    frame("2-signal")
    click("backtest.ai.ask")
    frame("3-ai")
    click("backtest.ai.open")
    frame("3b-ai-opened")
    click("Close")
    click("backtest.part", 1)
    frame("4-result")
    window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.7)).scroll(byDeltaX: 0, deltaY: -600)
    sleep(1)
    frame("5-result-below")
    window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.7)).scroll(byDeltaX: 0, deltaY: 2000)
    click("backtest.part", 2)
    frame("6-rules")
    click("backtest.period")
    frame("7-period")
  }
}
