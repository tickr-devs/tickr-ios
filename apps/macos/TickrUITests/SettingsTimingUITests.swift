import AppKit
import XCTest

/// Diagnostic only (never merged): how long the Settings window and its Trading tab take to show,
/// first time and again.
final class SettingsTimingUITests: XCTestCase {
  static let arguments = [
    "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES",
    "-showTour", "NO", "-apiBaseURL", "http://127.0.0.1:8766", "-appearance", "light",
  ]
  static let timeout: TimeInterval = 10

  @MainActor
  func testTimings() {
    let app = XCUIApplication()
    app.launchArguments = Self.arguments
    app.launchEnvironment["TICKR_FIXTURES"] = "1"
    app.launch()
    XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: Self.timeout))
    _ = XCTWaiter.wait(for: [XCTestExpectation(description: "idle")], timeout: 5)
    let general = app.descendants(matching: .any)["settings-tab-general"].firstMatch
    let trading = app.descendants(matching: .any)["settings-tab-trading"].firstMatch
    let generalTab = app.descendants(matching: .any)["settings-tab-notifications"].firstMatch
    for round in 1...3 {
      let start = Date()
      app.typeKey(",", modifierFlags: .command)
      while !general.exists { if Date().timeIntervalSince(start) > Self.timeout { break } }
      let open = Date().timeIntervalSince(start)
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "draw")], timeout: 1)
      let tabStart = Date()
      trading.click()
      let clicked = Date().timeIntervalSince(tabStart)
      // The trading pane's first static text after the click.
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "draw")], timeout: 1)
      generalTab.click()
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "draw")], timeout: 1)
      print("SETTINGS-TIMING round \(round): open \(Int(open * 1000)) ms, trading click \(Int(clicked * 1000)) ms")
      app.typeKey("w", modifierFlags: .command)
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "closed")], timeout: 2)
    }
    // A bare key press, for the harness's own time.
    for round in 1...3 {
      let start = Date()
      app.typeKey("§", modifierFlags: [])
      print("SETTINGS-TIMING keypress \(round): \(Int(Date().timeIntervalSince(start) * 1000)) ms")
    }
  }
}
