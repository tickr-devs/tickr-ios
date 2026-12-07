import AppKit
import XCTest

/// Diagnostic only (never merged): how long the Settings window and its Trading tab take to show,
/// first time after launch and again, over several launches.
final class SettingsTimingUITests: XCTestCase {
  static let arguments = [
    "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES",
    "-showTour", "NO", "-apiBaseURL", "http://127.0.0.1:8766", "-appearance", "light",
  ]
  static let timeout: TimeInterval = 10

  @MainActor
  private func wait(_ seconds: TimeInterval) {
    _ = XCTWaiter.wait(for: [XCTestExpectation(description: "wait")], timeout: seconds)
  }

  @MainActor
  private func timeOpen(_ app: XCUIApplication) -> Int {
    let general = app.descendants(matching: .any)["settings-tab-general"].firstMatch
    let start = Date()
    print("SETTINGS-MARK press \(start.timeIntervalSince1970)")
    app.typeKey(",", modifierFlags: .command)
    while !general.exists, Date().timeIntervalSince(start) < Self.timeout {}
    print("SETTINGS-MARK shown \(Date().timeIntervalSince1970)")
    return Int(Date().timeIntervalSince(start) * 1000)
  }

  @MainActor
  private func timeTab(_ app: XCUIApplication) -> Int {
    let trading = app.descendants(matching: .any)["settings-tab-trading"].firstMatch
    let start = Date()
    trading.click()
    return Int(Date().timeIntervalSince(start) * 1000)
  }

  @MainActor
  func testTimings() {
    for launch in 1...1 {
      let app = XCUIApplication()
      app.launchArguments = Self.arguments
      app.launchEnvironment["TICKR_FIXTURES"] = "1"
      app.launch()
      XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: Self.timeout))
      wait(8)
      var line = "SETTINGS-TIMING launch \(launch):"
      for round in 1...3 {
        let open = timeOpen(app)
        wait(1)
        let tab = timeTab(app)
        wait(1)
        app.descendants(matching: .any)["settings-tab-general"].firstMatch.click()
        wait(1)
        app.typeKey("w", modifierFlags: .command)
        wait(2)
        line += " r\(round) open \(open) trading \(tab);"
      }
      print(line)
      app.terminate()
    }
  }
}
