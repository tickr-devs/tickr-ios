import AppKit
import XCTest

/// Walks the first-run tour on the fixture API from its first tip to its last and keeps pictures
/// of the screen as fast as they can be taken through each move, so every move between tips can
/// be read frame by frame. It asserts only that the tour starts. A recording tool: it runs only
/// with TOUR_WALK set (`TEST_RUNNER_TOUR_WALK=1 xcodebuild … test`), never in the UI test job.
final class TourWalkUITests: XCTestCase {
  /// Environment variable of the fixture API (PreviewAPI.fixturesKey in the app) and its value.
  static let fixturesKey = "TICKR_FIXTURES"
  static let fixturesOn = "1"
  /// The same launch as TourMotionUITests: English, no restored windows, no tour of its own.
  static let arguments = [
    "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES",
    "-showTour", "NO", "-apiBaseURL", "http://127.0.0.1:8766",
  ]
  /// The appearance (`-appearance`): TOUR_APPEARANCE (light or dark), light by default.
  static let appearanceKey = "TOUR_APPEARANCE"
  static let defaultAppearance = "light"
  /// English text from the catalog: the Help menu, its Show the Tour item and the Next button.
  static let helpMenu = "Help"
  static let showTour = "Show the Tour"
  static let next = "Next"
  /// Tips in the tour: Next is pressed one time fewer.
  static let tips = 12
  /// How long an element may take to appear, and how long each move is watched, in seconds.
  static let timeout: TimeInterval = 10
  static let watchSeconds: TimeInterval = 2.5

  /// Environment variable that asks for the walk.
  static let walkKey = "TOUR_WALK"

  override func setUpWithError() throws {
    continueAfterFailure = false
    // One named variable of the test process's environment, never the whole of it.
    guard ProcessInfo.processInfo.environment[Self.walkKey] != nil else {
      throw XCTSkip("TOUR_WALK is not set: the tour walk is a recording tool")
    }
  }

  @MainActor
  func testWalkEveryTip() throws {
    let app = XCUIApplication()
    // One named variable of the test process's environment, never the whole of it.
    let appearance = ProcessInfo.processInfo.environment[Self.appearanceKey] ?? Self.defaultAppearance
    app.launchArguments = Self.arguments + ["-appearance", appearance]
    app.launchEnvironment[Self.fixturesKey] = Self.fixturesOn
    app.launch()
    XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: Self.timeout), "no window")
    let help = app.menuBars.menuBarItems[Self.helpMenu].firstMatch
    XCTAssertTrue(help.waitForExistence(timeout: Self.timeout), "no Help menu")
    help.click()
    let show = app.menuItems[Self.showTour].firstMatch
    XCTAssertTrue(show.waitForExistence(timeout: Self.timeout), "no Show the Tour item")
    show.click()
    let next = app.buttons[Self.next].firstMatch
    XCTAssertTrue(next.waitForExistence(timeout: Self.timeout), "no tour\n\(app.debugDescription)")
    watch(tip: 1)
    for tip in 2...Self.tips {
      next.click()
      watch(tip: tip)
    }
  }

  /// Pictures of the screen for `watchSeconds`, named for the tip, their order and time.
  @MainActor
  private func watch(tip: Int) {
    let start = Date()
    var frame = 0
    while Date().timeIntervalSince(start) < Self.watchSeconds {
      frame += 1
      let millis = Int(Date().timeIntervalSince(start) * 1000)
      let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      attachment.name = String(format: "tour-walk-tip%02d-%03d-%05dms", tip, frame, millis)
      attachment.lifetime = .keepAlways
      add(attachment)
    }
  }
}
