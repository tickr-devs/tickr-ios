import XCTest

/// A chip of the live flow that the universe left out says why on hover: its cause is the chip's
/// only explanation, since it opens nothing. Launched on the fixture API, where SPY is skipped as
/// an ETF (flow-v1.json).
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
  /// The skipped chip in flow-v1.json and a word of its cause as the help says it.
  static let skipped = "SPY"
  static let cause = "ETF"
  /// How long an element may take to appear, and how long the help may take after the pointer
  /// rests (the system's delay is about a second), in seconds.
  static let timeout: TimeInterval = 10
  static let helpTimeout: TimeInterval = 6

  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  func testASkippedChipSaysWhyOnHover() {
    let app = XCUIApplication()
    app.launchArguments = Self.arguments
    app.launchEnvironment[Self.fixturesKey] = Self.fixturesOn
    app.launch()
    // The card's identifier sits on each of its parts, so the chip is looked up by its own text
    // (value "SPY, skipped") inside the card's chip strip, a scroll view.
    let strip = app.scrollViews[Self.liveFlow].firstMatch
    XCTAssertTrue(strip.waitForExistence(timeout: Self.timeout), "live flow\n\(app.debugDescription)")
    let chip = strip.staticTexts
      .matching(NSPredicate(format: "value BEGINSWITH %@", Self.skipped)).firstMatch
    XCTAssertTrue(chip.waitForExistence(timeout: Self.timeout), "skipped chip\n\(app.debugDescription)")
    chip.hover()
    let help = app.helpTags.matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@",
      Self.cause, Self.cause)).firstMatch
    let shown = help.waitForExistence(timeout: Self.helpTimeout)
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.lifetime = .keepAlways
    add(picture)
    XCTAssertTrue(shown, "no hover help on the skipped chip\n\(app.debugDescription)")
  }
}
