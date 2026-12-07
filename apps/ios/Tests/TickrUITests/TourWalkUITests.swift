import XCTest

/// Walks the first-run tour from its first tip to its last at a steady pace, so a screen recording
/// taken beside it shows every move between tips, and keeps a screenshot of each tip once it has
/// settled. It asserts only that the tour starts and that Next stays reachable.
///
/// Run on a booted Simulator against a running bot API (for example `tickr demo`), with the
/// recording started first:
///   xcrun simctl io booted recordVideo --codec h264 tour.mp4 &
///   TEST_RUNNER_TOUR_WALK=1 xcodebuild test -project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour" \
///     -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
///     -only-testing:TickrUITests/TourWalkUITests -resultBundlePath walk.xcresult
/// Environment: TOUR_WALK (any value; without it the test is skipped, as a recording tool),
/// TOUR_API (default http://127.0.0.1:8776, the demo) and TOUR_LANGUAGE (default en), each passed
/// with the TEST_RUNNER_ prefix.
@MainActor
final class TourWalkUITests: XCTestCase {
  private static let defaultAPI = "http://127.0.0.1:8776"
  private static let defaultLanguage = "en"
  /// The tour's Next button, by its English title (`kit.tour.next`).
  private static let next = "Next"
  /// Tips in the tour: Next is pressed one time fewer.
  private static let tips = 12
  /// Seconds the app gets to load before the first tip, and how long each tip is watched.
  private static let start: TimeInterval = 5
  private static let watch: TimeInterval = 3
  /// Seconds to wait for the tour's Next button to appear.
  private static let wait: TimeInterval = 30

  /// One named variable of the test process's environment. Only named reads: the whole
  /// environment is never bound, printed or passed on.
  private static func variable(_ name: String) -> String? {
    ProcessInfo.processInfo.environment[name]
  }

  func testWalkEveryTip() throws {
    guard Self.variable("TOUR_WALK") != nil else {
      throw XCTSkip("TOUR_WALK is not set: the tour walk is a recording tool")
    }
    continueAfterFailure = false
    XCUIDevice.shared.orientation = .portrait
    let app = XCUIApplication()
    let api = Self.variable("TOUR_API") ?? Self.defaultAPI
    let language = Self.variable("TOUR_LANGUAGE") ?? Self.defaultLanguage
    // The tour as on a first run: shown, and not yet seen (Tour.showsKey, Tour.seenKey).
    app.launchArguments = ["-apiBaseURL", api, "-AppleLanguages", "(\(language))", "-askForNotifications", "NO",
      "-showTour", "YES", "-tourSeen", "NO"]
    app.launch()
    let next = app.buttons[Self.next].firstMatch
    XCTAssertTrue(next.waitForExistence(timeout: Self.wait), "no tour\n\(app.debugDescription)")
    pause(Self.start)
    keep("tip-01")
    for tip in 2...Self.tips {
      next.tap()
      pause(Self.watch)
      keep(String(format: "tip-%02d", tip))
    }
  }

  private func pause(_ seconds: TimeInterval) {
    _ = XCTWaiter.wait(for: [XCTestExpectation(description: "watch")], timeout: seconds)
  }

  private func keep(_ name: String) {
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
  }
}
