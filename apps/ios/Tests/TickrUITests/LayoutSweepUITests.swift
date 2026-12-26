import XCTest

/// Turns the phone on the Chart twice, for a film of the turn.
@MainActor
final class LayoutSweepUITests: XCTestCase {
  func testTurn() {
    XCUIDevice.shared.orientation = .portrait
    let given = ProcessInfo.processInfo.environment
    let panes = given["PANES"] ?? "YES"
    let app = XCUIApplication()
    app.launchArguments = [
      "-apiBaseURL", given["SWEEP_API"] ?? "", "-askForNotifications", "NO", "-showTour", "NO",
      "-oldTurn", given["LAYOUT"] ?? "NO", "-slowTurn", given["SLOW"] ?? "NO", "-chart.macd", panes, "-chart.rsi", panes,
      "-chart.stochastic", "NO", "-chart.atr", "NO", "-chart.obv", "NO",
    ]
    app.launch()
    let tab = app.buttons["tab.chart"]
    XCTAssertTrue(tab.waitForExistence(timeout: 60))
    tab.tap()
    sleep(12)
    if given["OLD"] == "ZOOM" {
      app.windows.firstMatch.pinch(withScale: 3, velocity: 2)
      sleep(8)
    }
    keep("upright")
    if let turns = given["TURNS"].flatMap(Int.init) {
      for _ in 0..<turns {
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(4)
        XCUIDevice.shared.orientation = .portrait
        sleep(4)
      }
      return
    }
    print("TURN to landscape \(Date.now.timeIntervalSince1970)")
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(10)
    keep("landscape")
    print("TURN back \(Date.now.timeIntervalSince1970)")
    XCUIDevice.shared.orientation = .portrait
    sleep(10)
    keep("back")
  }

  private func keep(_ name: String) {
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = name
    picture.lifetime = .keepAlways
    add(picture)
  }
}
