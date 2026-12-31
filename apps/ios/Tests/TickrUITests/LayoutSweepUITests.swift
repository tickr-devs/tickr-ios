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

  private func launch(demo: String) {
    app.launchArguments = ["-askForNotifications", "NO", "-showTour", "NO", "-demoDay", demo, "-AppleLanguages", "(\(language))"]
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
    app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@", id)).firstMatch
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
    if UIDevice.current.userInterfaceIdiom == .pad || session.contains("pad") { XCUIDevice.shared.orientation = .landscapeLeft }
    launch(demo: "NO")
    frame("1-signed-out")
    app.terminate()
    launch(demo: "YES")
    frame("2-demo-home")
    guard tap("home.settings") || tap("sidebar.settings") else { return frame("3-no-settings") }
    frame("3-demo-settings")
    if tap("settings.account") { frame("4-demo-account") }
  }
}
