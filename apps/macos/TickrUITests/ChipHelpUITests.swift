import XCTest

/// A chip of the live flow that the universe left out says why on hover, each time the pointer
/// comes back: its cause is the chip's only explanation, since it opens nothing. Launched on the
/// fixture API, where SPY is skipped as an ETF (flow-v1.json).
final class ChipHelpUITests: XCTestCase {
  /// Environment variable of the fixture API (PreviewAPI.fixturesKey in the app) and its value.
  static let fixturesKey = "TICKR_FIXTURES"
  static let fixturesOn = "1"
  /// English, no restored windows, no tour, a development address (no sign-in).
  static let arguments = [
    "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES",
    "-showTour", "NO", "-apiBaseURL", "http://127.0.0.1:8766",
  ]
  /// The Overview's Live flow card (LiveFlowCard.id).
  static let liveFlow = "overview-live-flow"
  /// The skipped chip in flow-v1.json.
  static let skipped = "SPY"
  /// Times the pointer comes back to the chip.
  static let visits = 3
  /// How long an element may take to appear, and how long the help may take to show or go after
  /// the pointer moves (the system's delay is about a second), in seconds.
  static let timeout: TimeInterval = 10
  static let helpTimeout: TimeInterval = 6

  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  func testASkippedChipSaysWhyEachTimeThePointerComesBack() {
    let app = XCUIApplication()
    app.launchArguments = Self.arguments
    app.launchEnvironment[Self.fixturesKey] = Self.fixturesOn
    app.launch()
    // The card's identifier sits on each of its parts: its title is the place the pointer goes
    // to between visits (it has no help), the chip is found by its own text ("SPY, skipped").
    let title = app.staticTexts.matching(identifier: Self.liveFlow).firstMatch
    XCTAssertTrue(title.waitForExistence(timeout: Self.timeout), "live flow\n\(app.debugDescription)")
    let chip = app.scrollViews[Self.liveFlow].firstMatch.staticTexts
      .matching(NSPredicate(format: "value BEGINSWITH %@", Self.skipped)).firstMatch
    XCTAssertTrue(chip.waitForExistence(timeout: Self.timeout), "skipped chip\n\(app.debugDescription)")
    // The chip's tooltip view lies over its text, so the pointer goes to the chip's middle
    // rather than to the text element, which XCTest then counts as covered.
    let middle = chip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    for visit in 1...Self.visits {
      middle.hover()
      let shown = app.helpTags.firstMatch.waitForExistence(timeout: Self.helpTimeout)
      let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      picture.name = "visit \(visit)"
      picture.lifetime = .keepAlways
      add(picture)
      XCTAssertTrue(shown, "no hover help on visit \(visit)\n\(app.debugDescription)")
      title.hover()
      XCTAssertTrue(app.helpTags.firstMatch.waitForNonExistence(timeout: Self.helpTimeout), "help stayed after visit \(visit)")
    }
  }
}
