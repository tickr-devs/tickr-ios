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
  static let settingsTip = "Paper or live trading"
  /// The tip shown before tip 9, counted from the first: Next is pressed this many times.
  static let stepsToChart = 8
  /// How long an element may take to appear, and how long each tip is given to settle, in seconds.
  static let timeout: TimeInterval = 10
  static let settleSeconds: TimeInterval = 1.5
  /// How long the move is watched once tip 10 shows, in seconds: well past the moment it settles.
  static let watchSeconds: TimeInterval = 3
  /// How far, in points, the new tip may move once shown (rounding of its frame).
  static let still: CGFloat = 1
  /// Half the widest tip (Tokens.Tour.tipWidth), in points: the title's corner is no farther than
  /// this from the middle of its tip. A tip grows about its middle as it shows
  /// (Tokens.Tour.tipShowScale), so while the title is still smaller by some share, its corner is
  /// off its place by at most that share of this distance.
  static let reach: CGFloat = 135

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
    XCTAssertNotNil(try titles(in: app, within: Self.timeout)[Self.chartTip],
      "not on the Chart tip\n\(app.debugDescription)")
    keep(XCUIScreen.main.screenshot(), name: "0000-before")

    // Watched until tip 10 has stood for `watchSeconds`, or for `timeout` if it never shows.
    let start = Date()
    next.click()
    var places: [CGRect] = []
    var shown: Date?
    var bothShown = 0
    var frame = 0
    while Date().timeIntervalSince(shown ?? start) < (shown == nil ? Self.timeout : Self.watchSeconds) {
      frame += 1
      let millis = Int(Date().timeIntervalSince(start) * 1000)
      keep(XCUIScreen.main.screenshot(), name: String(format: "%04d-%05dms", frame, millis))
      let look = try titles(in: app)
      if let tip = look[Self.settingsTip] {
        if shown == nil { shown = Date() }
        places.append(tip)
        if look[Self.chartTip] != nil { bothShown += 1 }
      }
    }
    keep(XCUIScreen.main.screenshot(), name: "9999-after")

    let place = try XCTUnwrap(places.last, "tip 10 never showed\n\(app.debugDescription)")
    for look in places {
      let travel = max(abs(look.minX - place.minX), abs(look.minY - place.minY))
      let growth = max(1 - look.width / place.width, 0) * Self.reach
      XCTAssertLessThanOrEqual(travel, Self.still + growth, "tip 10 moved \(travel) pt after it showed: \(places)")
    }
    XCTAssertEqual(bothShown, 0, "tips 9 and 10 showed together in \(bothShown) looks")
  }

  /// Where the titles of tips 9 and 10 stand on screen, by title, from one fresh snapshot of the
  /// app: every title and frame read in a look comes from the same moment. A tip's title reads as
  /// the label of its text; a query matching that label kept answering from an older picture of
  /// the app and missed a tip that was showing.
  @MainActor
  private func titles(in app: XCUIApplication) throws -> [String: CGRect] {
    let wanted: Set = [Self.chartTip, Self.settingsTip]
    var found: [String: CGRect] = [:]
    var pending = [try app.snapshot()]
    while let node = pending.popLast() {
      if node.elementType == .staticText {
        let words = [node.label, node.value as? String].compactMap { $0 }
        if let title = words.first(where: wanted.contains) { found[title] = node.frame }
      }
      pending.append(contentsOf: node.children)
    }
    return found
  }

  /// `titles(in:)`, looked at again until it holds one or `seconds` have passed.
  @MainActor
  private func titles(in app: XCUIApplication, within seconds: TimeInterval) throws -> [String: CGRect] {
    let start = Date()
    repeat {
      let found = try titles(in: app)
      if !found.isEmpty { return found }
    } while Date().timeIntervalSince(start) < seconds
    return [:]
  }

  /// Keeps `screenshot` with the run, named for its order and time.
  private func keep(_ screenshot: XCUIScreenshot, name: String) {
    let attachment = XCTAttachment(screenshot: screenshot)
    attachment.name = "tour-motion-\(name)"
    attachment.lifetime = .keepAlways
    add(attachment)
  }
}
