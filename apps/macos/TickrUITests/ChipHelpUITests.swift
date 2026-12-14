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
  func skip_testASkippedChipSaysWhyOnHover() {
    continueAfterFailure = true
    let app = XCUIApplication()
    app.launchArguments = Self.arguments
    app.launchEnvironment[Self.fixturesKey] = Self.fixturesOn
    app.launch()
    hoverSkipped(app, phase: "shown day")
    // Control: the same chip again on the same day after the pointer leaves.
    app.staticTexts.matching(identifier: Self.liveFlow).firstMatch.hover()
    XCTAssertTrue(app.helpTags.firstMatch.waitForNonExistence(timeout: Self.helpTimeout), "help stayed (same day)")
    hoverSkipped(app, phase: "shown day again")
    let back = app.buttons["Previous Day"].firstMatch
    XCTAssertTrue(back.waitForExistence(timeout: Self.timeout), "previous day")
    if back.isEnabled {
      back.click()
      // The pointer leaves the strip first, so the first day's help is gone before the hover.
      app.staticTexts.matching(identifier: Self.liveFlow).firstMatch.hover()
      XCTAssertTrue(app.helpTags.firstMatch.waitForNonExistence(timeout: Self.helpTimeout), "help stayed")
      hoverSkipped(app, phase: "previous day")
    } else {
      XCTFail("previous day disabled")
    }
  }

  /// Which views in the flow card show their help again after the pointer leaves.
  @MainActor
  func testBReentryByTarget() {
    continueAfterFailure = true
    let app = XCUIApplication()
    app.launchArguments = Self.arguments
    app.launchEnvironment[Self.fixturesKey] = Self.fixturesOn
    app.launch()
    let away = app.staticTexts.matching(identifier: Self.liveFlow).firstMatch
    XCTAssertTrue(away.waitForExistence(timeout: Self.timeout), "title")
    let window = app.windows.firstMatch
    let targets: [(String, XCUIElement)] = [
      ("spy", window.staticTexts.matching(NSPredicate(format: "value BEGINSWITH %@", "SPY")).firstMatch),
      ("abcd", window.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "ABCD")).firstMatch),
      ("wxyz", window.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "WXYZ")).firstMatch),
      ("toolbar", app.buttons["Previous Day"].firstMatch),
    ]
    for (name, element) in targets {
      guard element.waitForExistence(timeout: Self.timeout) else {
        print("PROBE \(name): missing")
        continue
      }
      for round in 1...5 {
        element.hover()
        let shown = app.helpTags.firstMatch.waitForExistence(timeout: Self.helpTimeout)
        print("PROBE \(name) round \(round): shown=\(shown)")
        // Far from the card (the sidebar), long enough for the system's tooltip to cool down.
        app.buttons["sidebar-overview"].firstMatch.hover()
        let gone = app.helpTags.firstMatch.waitForNonExistence(timeout: Self.helpTimeout)
        print("PROBE \(name) round \(round): gone=\(gone)")
        Thread.sleep(forTimeInterval: 2)
      }
    }
  }

  /// Control: a toolbar button's help shown, left and shown again.
  @MainActor
  func skip_testAToolbarHelpShowsAgain() {
    continueAfterFailure = true
    let app = XCUIApplication()
    app.launchArguments = Self.arguments
    app.launchEnvironment[Self.fixturesKey] = Self.fixturesOn
    app.launch()
    let today = app.buttons["Previous Day"].firstMatch
    XCTAssertTrue(today.waitForExistence(timeout: Self.timeout), "button")
    let away = app.staticTexts.matching(identifier: Self.liveFlow).firstMatch
    XCTAssertTrue(away.waitForExistence(timeout: Self.timeout), "title")
    for round in 1...2 {
      today.hover()
      let shown = app.helpTags.firstMatch.waitForExistence(timeout: Self.helpTimeout)
      print("PROBE toolbar round \(round): shown=\(shown)")
      away.hover()
      _ = app.helpTags.firstMatch.waitForNonExistence(timeout: Self.helpTimeout)
    }
  }

  @MainActor
  private func hoverSkipped(_ app: XCUIApplication, phase: String) {
    // The card's identifier sits on each of its parts, so the chip is looked up by its own text
    // (value "SPY, skipped") inside the card's chip strip, a scroll view.
    let strip = app.windows.firstMatch
    XCTAssertTrue(strip.waitForExistence(timeout: Self.timeout), "\(phase): live flow")
    let chip = strip.staticTexts
      .matching(NSPredicate(format: "value BEGINSWITH %@", Self.skipped)).firstMatch
    guard chip.waitForExistence(timeout: Self.timeout) else {
      XCTFail("\(phase): skipped chip\n\(strip.debugDescription)")
      return
    }
    chip.hover()
    let shown = app.helpTags.firstMatch.waitForExistence(timeout: Self.helpTimeout)
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = phase
    picture.lifetime = .keepAlways
    add(picture)
    print("PROBE \(phase): help tag shown=\(shown)\n\(app.helpTags.firstMatch.debugDescription)\nSTRIP\n\(strip.debugDescription)")
    XCTAssertTrue(shown, "\(phase): no hover help on the skipped chip")
  }
}
