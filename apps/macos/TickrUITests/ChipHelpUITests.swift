import XCTest

/// A chip of the live flow that the universe left out says why on hover, each time the pointer
/// comes back: its cause is the chip's only explanation, since it opens nothing. Launched on the
/// fixture API, where SPY is skipped as an ETF (flow-v1.json): the row moves while the bot runs and
/// stands still while it is stopped, and each row carries its help in its own way.
final class ChipHelpUITests: XCTestCase {
  /// Environment variable of the fixture API (PreviewAPI.fixturesKey in the app) and its value.
  static let fixturesKey = "TICKR_FIXTURES"
  static let fixturesOn = "1"
  /// The variable that names another status fixture (PreviewAPI.statusKey), and a stopped bot's.
  static let statusKey = "TICKR_FIXTURES_STATUS"
  static let stopped = "status-response-v1.operator-stopped.json"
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
  /// Points the pointer moves along the moving row to find a chip with help: half the least chip
  /// (Tokens.Size.flowChip), so none is passed over.
  static let step: CGFloat = 48
  /// How long an element may take to appear, and how long the help may take to show or go after
  /// the pointer moves (the system's delay is about a second), in seconds.
  static let timeout: TimeInterval = 10
  static let helpTimeout: TimeInterval = 6
  /// How long to wait for the help at each step along the moving row, in seconds.
  static let stepTimeout: TimeInterval = 3

  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  func testASkippedChipOfTheStillRowSaysWhyEachTime() {
    let app = launch(status: Self.stopped)
    let chip = row(app).staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", Self.skipped)).firstMatch
    XCTAssertTrue(chip.waitForExistence(timeout: Self.timeout), "skipped chip\n\(app.debugDescription)")
    let middle = chip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
    for visit in 1...Self.visits {
      middle.hover()
      XCTAssertTrue(help(app).waitForExistence(timeout: Self.helpTimeout), "no help on visit \(visit)\n\(app.debugDescription)")
      leave(app, visit: visit)
    }
  }

  /// The moving row draws its chips where Core Animation has taken them, which no element tells:
  /// the pointer goes along the row, which stands still under it, until a chip shows help (the
  /// skipped one, or the one whose change is unknown; the others have none).
  @MainActor
  func testTheMovingRowShowsAChipsHelpEachTime() {
    let app = launch()
    let strip = row(app)
    XCTAssertTrue(strip.waitForExistence(timeout: Self.timeout), "chips\n\(app.debugDescription)")
    // The row exists a moment before it is laid out; until then its frame is empty.
    let shown = Date()
    while strip.frame.width <= Self.step, Date().timeIntervalSince(shown) < Self.timeout {}
    let start = strip.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
    for visit in 1...Self.visits {
      let found = stride(from: Self.step, to: strip.frame.width, by: Self.step).contains { along in
        start.withOffset(CGVector(dx: along, dy: 0)).hover()
        return help(app).waitForExistence(timeout: Self.stepTimeout)
      }
      XCTAssertTrue(found, "no help on visit \(visit)\n\(app.debugDescription)")
      leave(app, visit: visit)
    }
  }

  @MainActor
  private func launch(status: String? = nil) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchArguments = Self.arguments
    app.launchEnvironment[Self.fixturesKey] = Self.fixturesOn
    if let status { app.launchEnvironment[Self.statusKey] = status }
    app.launch()
    return app
  }

  @MainActor
  private func row(_ app: XCUIApplication) -> XCUIElement { app.scrollViews[Self.liveFlow].firstMatch }

  /// The system's help tag on the screen; it tells its frame but not its words.
  @MainActor
  private func help(_ app: XCUIApplication) -> XCUIElement { app.helpTags.firstMatch }

  /// Keeps a picture of the help, then takes the pointer to the card's title, which has none.
  @MainActor
  private func leave(_ app: XCUIApplication, visit: Int) {
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = "visit \(visit)"
    picture.lifetime = .keepAlways
    add(picture)
    app.staticTexts.matching(identifier: Self.liveFlow).firstMatch.hover()
    XCTAssertTrue(help(app).waitForNonExistence(timeout: Self.helpTimeout), "help stayed after visit \(visit)")
  }
}
