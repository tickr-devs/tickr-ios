import Foundation
import UIKit
import XCTest

/// Pictures of the app without an account; this branch is never merged.
@MainActor
final class LayoutSweepUITests: XCTestCase {
  private let app = XCUIApplication()
  private var session = ""
  private var language = "en"

  override func setUp() async throws {
    continueAfterFailure = true
    session = ProcessInfo.processInfo.environment["FRAMES_SESSION"] ?? "none"
    language = ProcessInfo.processInfo.environment["FRAMES_LANGUAGE"] ?? "en"
  }

  private func launch(demo: String, tour: String = "NO") {
    app.launchArguments = ["-askForNotifications", "NO", "-showTour", tour, "-demoDay", demo, "-AppleLanguages", "(\(language))"]
    app.launch()
    sleep(10)
  }

  private func frame(_ name: String) {
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = "\(session)-\(name)"
    picture.lifetime = .keepAlways
    add(picture)
    print("SAY picture \(name)")
  }

  private func find(_ id: String) -> XCUIElement {
    app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ OR (elementType == 9 AND label == %@)", id, id)).firstMatch
  }

  @discardableResult private func tap(_ id: String) -> Bool {
    let element = find(id)
    guard element.waitForExistence(timeout: 15) else {
      print("SAY no \(id)")
      print(app.debugDescription)
      return false
    }
    for _ in 0..<4 where !element.isHittable { app.swipeUp() }
    element.tap()
    sleep(3)
    return true
  }

  func testSignedOut() {
    let wide = UIDevice.current.userInterfaceIdiom == .pad || session.contains("duo")
    if wide { XCUIDevice.shared.orientation = .landscapeLeft }
    launch(demo: "NO")
    frame("01-sign-in")
    if tap("guest-app-settings") {
      frame("02-app-settings")
      if tap("settings-tab-account") { frame("03-account") }
      app.terminate()
      launch(demo: "NO")
    }
    if tap("guest-demo-day") { frame("04-demo") }
    if tap("home.settings") || tap("sidebar.settings") || tap("Settings") {
      frame("05-demo-settings")
      if tap("settings.account") { frame("06-after-sign-in") }
      if tap("settings-tab-app") { frame("07-demo-appearance") }
      if tap("settings-close") { frame("08-demo-again") }
    }
    app.terminate()
    launch(demo: "YES")
    if tap("guest-banner-sign-in") { frame("09-after-banner-sign-in") }
    app.terminate()
    launch(demo: "NO", tour: "YES")
    if tap("guest-demo-day") {
      sleep(4)
      frame("10-tour-starts")
    }
  }
}
