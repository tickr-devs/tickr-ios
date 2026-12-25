import Foundation
import XCTest

/// Pictures and measured places of a few states, against `.github/frames/bot.py`; this branch is never merged.
@MainActor
final class LayoutSweepUITests: XCTestCase {
  private let app = XCUIApplication()
  private var session = ""
  private var language = "en"
  private var began = Date()

  override func setUp() async throws {
    continueAfterFailure = true
    session = ProcessInfo.processInfo.environment["FRAMES_SESSION"] ?? "none"
    language = ProcessInfo.processInfo.environment["FRAMES_LANGUAGE"] ?? "en"
    XCUIDevice.shared.orientation = .portrait
  }

  /// Tells the pretend bot its next state. A plain socket: no App Transport Security rule applies.
  private func tell(_ query: String) {
    var input: InputStream?
    var output: OutputStream?
    Stream.getStreamsToHost(withName: "127.0.0.1", port: 8811, inputStream: &input, outputStream: &output)
    guard let input, let output else { return XCTFail("no way to the pretend bot") }
    input.open()
    output.open()
    let ask = Array("GET /\(session)/__ctl?\(query) HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n".utf8)
    XCTAssertEqual(output.write(ask, maxLength: ask.count), ask.count)
    var answer = [UInt8](repeating: 0, count: 512)
    let got = input.read(&answer, maxLength: answer.count)
    XCTAssertGreaterThan(got, 0, "the pretend bot did not answer")
    input.close()
    output.close()
    say("told \(query)")
  }

  private func say(_ text: String) { print("SAY \(String(format: "%.2f", Date().timeIntervalSince(began))) \(text)") }

  private func launch(at address: String? = nil, _ more: [String] = []) {
    app.launchArguments = more + ["-apiBaseURL", address ?? "http://127.0.0.1:8811/\(session)/open", "-askForNotifications", "NO",
      "-showTour", "NO", "-demoDay", "NO", "-AppleLanguages", "(\(language))"]
    app.launch()
    began = Date()
  }

  private func frame(_ name: String) {
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = "\(session)-\(name)"
    picture.lifetime = .keepAlways
    add(picture)
    say("picture \(name)")
  }

  /// The element whose id is `id`, or whose label begins with it.
  private func find(_ id: String) -> XCUIElement {
    app.descendants(matching: .any)
      .matching(NSPredicate(format: "identifier == %@ OR label BEGINSWITH %@", id, id)).firstMatch
  }

  private func place(_ names: [String]) {
    for name in names {
      let element = find(name)
      guard element.exists else { continue }
      let box = element.frame
      print("AT \(String(format: "%.2f", Date().timeIntervalSince(began))) \(name) y \(box.minY) h \(box.height) on \(element.isEnabled) '\(element.label)'")
    }
  }

  private func tap(_ id: String) {
    let element = find(id)
    guard element.waitForExistence(timeout: 20) else {
      print(app.debugDescription)
      return XCTFail("no \(id)")
    }
    for _ in 0..<5 where !element.isHittable { app.swipeUp() }
    element.tap()
    sleep(2)
  }

  private func openSettings() {
    tap("home.settings")
    tap("settings.status")
    sleep(2)
  }

  /// iPad: nothing below the live flow may move when the day's flow arrives.
  func testStrip() {
    tell("flow_delay=12")
    launch()
    let buttons = ["Close MVLD", "Close all", "Pause new entries", "Stop the bot"]
    XCTAssertTrue(find(buttons[0]).waitForExistence(timeout: 20))
    place(buttons)
    frame("1")
    for step in 0..<8 {
      place(buttons)
      if step == 2 { frame("2") }
      sleep(1)
    }
    sleep(4)
    place(buttons)
    frame("3")
    print(app.debugDescription)
  }

  /// iPad: a stopped bot whose entries are paused too.
  func testStoppedAndPaused() {
    tell("bot=stopped&pause=1")
    launch()
    sleep(12)
    frame("1")
  }

  /// iPhone: the bot sheet and the row behind it when the link goes and comes back.
  func testSheetHeading() {
    launch()
    openSettings()
    tap("settings.botControl")
    let rows = ["Bot ·", "botControl.entries", "botControl.stop", "botControl.cancel"]
    place(rows)
    frame("1-linked")
    tell("cut=now")
    for step in 0..<12 {
      sleep(2)
      place(rows)
      if step == 1 || step == 5 { frame("2-cut-\(step)") }
    }
    frame("3-cut")
    tell("cut=no")
    for _ in 0..<6 {
      sleep(3)
      place(rows)
    }
    frame("4-back")
  }

  /// iPhone: Start held, and the link is lost with that very command.
  func testStartLost() {
    tell("bot=stopped")
    launch()
    openSettings()
    let start = "Start the bot"
    let card = find(start)
    guard card.waitForExistence(timeout: 20) else {
      print(app.debugDescription)
      return XCTFail("no Start")
    }
    place([start])
    frame("1-ready")
    tell("cut=post")
    card.press(forDuration: 1.8)
    say("released")
    frame("2-released")
    for step in 0..<6 {
      place([start])
      if step == 0 || step == 2 { frame("3-lost-\(step)") }
      sleep(1)
    }
    frame("4-lost")
    tell("cut=no")
    for _ in 0..<6 {
      sleep(3)
      place([start])
    }
    frame("5-back")
  }

  /// iPad upright: the open position's label beside the sale of the same symbol.
  func testPositionLabel() {
    launch(at: "http://127.0.0.1:8811/\(session)/exit", ["-chart.symbol", "MVLD"])
    let row = app.buttons["sidebar-chart"]
    sleep(6)
    if !row.exists { app.buttons["Show Sidebar"].tap(); sleep(2) }
    row.tap()
    sleep(2)
    if row.isHittable, app.buttons["Hide Sidebar"].exists { app.buttons["Hide Sidebar"].tap() }
    sleep(6)
    frame("1-usual")
    let expand = app.buttons["Full screen chart"]
    let whole = expand.exists ? expand : app.buttons
      .matching(NSPredicate(format: "label CONTAINS[c] 'whole screen' OR label CONTAINS[c] 'full screen'")).firstMatch
    guard whole.waitForExistence(timeout: 10) else {
      print(app.debugDescription)
      return XCTFail("no whole screen button")
    }
    whole.tap()
    sleep(5)
    frame("2-full")
    print(app.debugDescription)
  }
}
