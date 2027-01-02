import UIKit
import XCTest

/// Pictures of the Backtest against `.github/frames/backtest_server.py`; this branch is never merged.
@MainActor
final class BacktestSweepUITests: XCTestCase {
  private let app = XCUIApplication()
  private var session = ""
  private var pad: Bool { ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("iPad") == true }

  override func setUp() async throws {
    continueAfterFailure = true
    session = ProcessInfo.processInfo.environment["FRAMES_SESSION"] ?? "none"
    XCUIDevice.shared.orientation = pad ? .landscapeLeft : .portrait
  }

  private func frame(_ name: String) {
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = "\(session)-\(name)"
    picture.lifetime = .keepAlways
    add(picture)
  }

  private func all(_ id: String) -> XCUIElementQuery {
    app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ OR label ==[c] %@", id, id))
  }

  @discardableResult
  private func tap(_ id: String, _ place: Int = 0, wait: TimeInterval = 20) -> Bool {
    let element = all(id).element(boundBy: place)
    guard element.waitForExistence(timeout: wait) else {
      print("SAY no \(id)\n\(app.debugDescription)")
      XCTFail("no \(id)")
      return false
    }
    for _ in 0..<4 where !element.isHittable { app.swipeUp() }
    guard element.isHittable else { XCTFail("\(id) is out of reach"); return false }
    element.tap()
    sleep(2)
    return true
  }

  private func pages(_ name: String, _ count: Int) {
    for page in 1...count {
      frame("\(name)-\(page)")
      if page < count { app.swipeUp(velocity: .slow); sleep(1) }
    }
    for _ in 1...count { app.swipeDown(velocity: .fast) }
    sleep(1)
  }

  func testBacktest() {
    app.launchArguments = ["-apiBaseURL", "http://127.0.0.1:8813/\(session)/open", "-askForNotifications", "NO",
      "-showTour", "NO", "-demoDay", "NO", "-AppleLanguages", "(en)"]
    app.launch()
    sleep(6)
    frame("0-start")
    if pad {
      if !all("sidebar-backtest").firstMatch.waitForExistence(timeout: 15) { frame("no-sidebar"); print(app.debugDescription) }
      tap("sidebar-backtest")
    } else {
      tap("tab.lab")
    }
    sleep(12)
    pages("1-day", pad ? 2 : 3)
    tap("backtest.stock", 1)
    sleep(3)
    frame("2-stock")
    if !pad { pages("2-stock", 3) }
    tap("backtest.chart.signal", 2)
    frame("3-signal")
    tap("backtest.ai.ask")
    sleep(2)
    if all("New chat").firstMatch.exists {
      tap("New chat")
      // The chat asks once more before it deletes the old one.
      if all("Keep this chat").firstMatch.exists { tap("New chat") }
      sleep(1)
    }
    frame("4-ai-empty")
    tap("backtest.ai.question", 1)
    sleep(2)
    frame("5-ai-works")
    sleep(10)
    frame("6-ai-answer")
    tap("backtest.ai.open")
    sleep(8)
    frame("7-ai-opened")
    if pad { tap("Close") }
    pages("8-result", pad ? 2 : 4)
    tap("Rules")
    pages("9-rules", pad ? 2 : 4)
    tap("backtest.period")
    sleep(1)
    frame("10-period")
  }
}
