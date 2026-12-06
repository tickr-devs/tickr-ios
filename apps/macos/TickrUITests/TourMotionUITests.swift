import AppKit
import XCTest

/// The first-run tour's move from tip 9 (Chart, in the main window) to tip 10 (the Settings
/// window's trading tab) on the fixture API: the new tip shows once, at its own place, and never
/// travels. Pictures of the screen through the move are kept as the run's attachments, so the
/// motion can be read frame by frame.
final class TourMotionUITests: XCTestCase {
  /// Environment variable of the fixture API (PreviewAPI.fixturesKey in the app) and its value.
  static let fixturesKey = "TICKR_FIXTURES"
  static let fixturesOn = "1"
  /// English, no restored windows, no first-run tour of its own (the fixture run never starts
  /// it), and a development address that needs no sign-in.
  static let arguments = [
    "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES",
    "-showTour", "NO", "-apiBaseURL", "http://127.0.0.1:8766", "-appearance", "light",
  ]
  /// English text from the catalog: the Help menu, its Show the Tour item (TourWords.menu), the
  /// tour's Next button and the titles of tips 9 and 10.
  static let helpMenu = "Help"
  static let showTour = "Show the Tour"
  static let next = "Next"
  static let chartTip = "Entries, exits and the stop on the price"
  static let settingsTip = "Live, broker key and limits"
  /// The tip shown before tip 9, counted from the first: Next is pressed this many times.
  static let stepsToChart = 8
  /// How long an element may take to appear, and how long each tip is given to settle, in seconds.
  static let timeout: TimeInterval = 10
  static let settleSeconds: TimeInterval = 1.5
  /// How long the move is watched after Next, in seconds: well past the moment it settles.
  static let watchSeconds: TimeInterval = 8
  /// How far, in points, the new tip may move once shown (rounding of its frame).
  static let still: CGFloat = 1

  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  func testTipNineToTenShowsOnceInPlace() throws {
    let app = XCUIApplication()
    app.launchArguments = Self.arguments
    app.launchEnvironment[Self.fixturesKey] = Self.fixturesOn
    app.launch()
    XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: Self.timeout), "no window")
    // The tour from its first tip, as Help › Show the Tour starts it.
    let help = app.menuBars.menuBarItems[Self.helpMenu].firstMatch
    XCTAssertTrue(help.waitForExistence(timeout: Self.timeout), "no Help menu")
    help.click()
    let show = app.menuItems[Self.showTour].firstMatch
    XCTAssertTrue(show.waitForExistence(timeout: Self.timeout), "no Show the Tour item")
    show.click()
    let next = app.buttons[Self.next].firstMatch
    XCTAssertTrue(next.waitForExistence(timeout: Self.timeout), "no tour\n\(app.debugDescription)")
    for _ in 0..<Self.stepsToChart {
      next.click()
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: Self.settleSeconds)
    }
    _ = XCTWaiter.wait(for: [XCTestExpectation(description: "probe")], timeout: Self.settleSeconds)
    for element in app.staticTexts.allElementsBoundByIndex {
      print("PROBE static label=[\(element.label)] value=[\(String(describing: element.value))] id=[\(element.identifier)]")
    }
    print("PROBE subscript=\(app.staticTexts[Self.chartTip].exists) any=\(text(Self.chartTip, in: app).exists)")
    XCTAssertTrue(text(Self.chartTip, in: app).waitForExistence(timeout: Self.timeout),
      "not on the Chart tip\n\(app.debugDescription)")
    keep(XCUIScreen.main.screenshot(), name: "0000-before")

    let start = Date()
    next.click()
    var places: [CGRect] = []
    var bothShown = 0
    var frame = 0
    while Date().timeIntervalSince(start) < Self.watchSeconds {
      frame += 1
      let millis = Int(Date().timeIntervalSince(start) * 1000)
      keep(XCUIScreen.main.screenshot(), name: String(format: "%04d-%05dms", frame, millis))
      let tip = text(Self.settingsTip, in: app)
      let old = text(Self.chartTip, in: app)
      if tip.exists {
        places.append(tip.frame)
        if old.exists { bothShown += 1 }
      }
    }
    keep(XCUIScreen.main.screenshot(), name: "9999-after")

    let first = try XCTUnwrap(places.first, "tip 10 never showed\n\(app.debugDescription)")
    let travel = places.map { max(abs($0.minX - first.minX), abs($0.minY - first.minY)) }.max() ?? 0
    XCTAssertLessThanOrEqual(travel, Self.still, "tip 10 moved \(travel) pt after it showed: \(places)")
    XCTAssertEqual(bothShown, 0, "tips 9 and 10 showed together in \(bothShown) looks")
  }

  /// The text `words` wherever the app shows it: a tip's title reads as the label of its text, which
  /// the plain subscript does not find on macOS.
  @MainActor
  private func text(_ words: String, in app: XCUIApplication) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", words, words)).firstMatch
  }

  /// Keeps `screenshot` with the run, named for its order and time.
  private func keep(_ screenshot: XCUIScreenshot, name: String) {
    let attachment = XCTAttachment(screenshot: screenshot)
    attachment.name = "tour-motion-\(name)"
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
