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

  // MARK: - the recheck list, against the demo's own day

  private static let demo = "http://127.0.0.1:8776"

  /// Taps `id` (an id or the beginning of a label) if the screen has it; says so when it has not.
  @discardableResult
  private func go(_ id: String) -> Bool {
    let element = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label BEGINSWITH %@", id, id)).firstMatch
    guard element.waitForExistence(timeout: 6) else {
      say("MISS \(id)")
      return false
    }
    for _ in 0..<5 where !element.isHittable { app.swipeUp() }
    guard element.isHittable else {
      say("MISS \(id), not reachable")
      return false
    }
    element.tap()
    sleep(3)
    return true
  }

  /// The screen from its top to its end, at most `pages` pictures.
  private func pages(_ name: String, _ pages: Int = 4) {
    frame(name)
    var last = XCUIScreen.main.screenshot().pngRepresentation
    for page in 1..<pages {
      app.swipeUp()
      sleep(1)
      let next = XCUIScreen.main.screenshot().pngRepresentation
      if next == last { break }
      last = next
      frame("\(name)-\(page)")
    }
    for _ in 0..<pages { app.swipeDown() }
  }

  func testPhoneSideways() {
    launch(at: Self.demo)
    sleep(6)
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    pages("home", 3)
    if go("tab.positions") { pages("positions", 3) }
    if go("tab.chart") {
      frame("chart")
      print(app.debugDescription)
    }
    XCUIDevice.shared.orientation = .portrait
    sleep(4)
    if go("tab.chart") {
      frame("chart-upright")
      print(app.debugDescription)
    }
    if go("tab.home"), go("home.funnel"), go("funnel.stage") {
      frame("symbols")
      let field = app.descendants(matching: .any)
        .matching(NSPredicate(format: "elementType IN %@", [XCUIElement.ElementType.searchField.rawValue,
          XCUIElement.ElementType.textField.rawValue])).firstMatch
      if field.waitForExistence(timeout: 5) {
        field.tap()
        field.typeText("zzqq")
        sleep(2)
        frame("symbols-none")
      } else {
        say("MISS search field")
      }
    }
  }

  func testPhoneLargest() {
    launch(at: Self.demo, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
    sleep(6)
    pages("home", 3)
    for tab in ["positions", "chart", "activity", "lab"] where go("tab.\(tab)") { pages(tab, 3) }
  }

  func testTourSteps() {
    launch(at: Self.demo)
    app.terminate()
    if let place = app.launchArguments.firstIndex(of: "-showTour") { app.launchArguments[place + 1] = "YES" }
    app.launch()
    sleep(8)
    for step in 0..<14 {
      frame("step\(step)")
      let next = app.buttons.matching(NSPredicate(format: "label IN %@", ["Next", "Start", "Start the tour", "Siguiente"])).firstMatch
      guard next.waitForExistence(timeout: 4), next.isHittable else {
        print(app.debugDescription)
        break
      }
      next.tap()
      sleep(4)
    }
  }

  private func section(_ name: String) -> Bool {
    let row = app.buttons["sidebar-\(name)"]
    if !row.exists || !row.isHittable {
      let show = app.buttons.matching(NSPredicate(format: "label IN %@", ["Show Sidebar", "Mostrar barra lateral"])).firstMatch
      if show.exists { show.tap(); sleep(2) }
    }
    guard row.waitForExistence(timeout: 5), row.isHittable else {
      say("MISS section \(name)")
      print(app.debugDescription)
      return false
    }
    row.tap()
    sleep(2)
    let hide = app.buttons.matching(NSPredicate(format: "label IN %@", ["Hide Sidebar", "Ocultar barra lateral"])).firstMatch
    if XCUIDevice.shared.orientation.isPortrait, hide.exists, hide.isHittable { hide.tap() }
    sleep(3)
    return true
  }

  func testPadUpright() {
    launch(at: Self.demo)
    sleep(8)
    pages("overview", 3)
    if go("Show all") {
      frame("watching-all")
      if !go("card-sheet.close") { print(app.debugDescription) }
    }
    for name in ["chart", "trades", "risk", "lab"] where section(name) { pages(name, 4) }
    if section("overview") {
      let gear = app.buttons.matching(NSPredicate(format: "label IN %@", ["Settings", "Configuración", "Ajustes"])).firstMatch
      if gear.waitForExistence(timeout: 5) { gear.tap(); sleep(3); pages("settings", 4) } else { say("MISS gear") }
    }
    print(app.debugDescription)
  }

  func testPadSideways() {
    launch(at: Self.demo)
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(8)
    pages("overview", 2)
    if section("chart") {
      frame("chart")
      print(app.debugDescription)
      let symbol = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Symbol' OR identifier CONTAINS 'symbol'")).firstMatch
      if symbol.exists, symbol.isHittable {
        symbol.tap()
        sleep(3)
        frame("chart-symbols")
        let field = app.textFields.firstMatch.exists ? app.textFields.firstMatch : app.searchFields.firstMatch
        if field.waitForExistence(timeout: 4) {
          field.tap()
          sleep(2)
          frame("chart-keyboard")
          print(app.debugDescription)
        } else { say("MISS symbol field") }
      } else { say("MISS chart symbol") }
    }
    XCUIDevice.shared.orientation = .portrait
  }

  /// iPhone: every tab, Settings' pages and a few sheets; nothing is held, no command is sent.
  func testPhoneWalk() {
    launch(at: Self.demo)
    sleep(6)
    pages("home", 2)
    for tab in ["positions", "chart", "activity", "lab"] where go("tab.\(tab)") { pages(tab, 4) }
    if go("tab.activity") {
      let panes = app.buttons.matching(identifier: "activity.section")
      for index in 1..<max(2, panes.count) where panes.element(boundBy: index).exists {
        panes.element(boundBy: index).tap()
        sleep(3)
        frame("activity-pane\(index)")
      }
      if panes.firstMatch.exists { panes.firstMatch.tap(); sleep(2) }
      if go("MVLD") {
        frame("trade")
        go("card-sheet.close")
      }
      print(app.debugDescription)
    }
    if go("tab.chart"), go(language == "es" ? "Herramientas del gráfico" : "Chart tools") {
      frame("chart-tools")
      go("card-sheet.close")
      print(app.debugDescription)
    }
    if go("tab.home"), go("home.daySwitch") {
      frame("day")
      if go("22") || go(language == "es" ? "martes 22" : "Tuesday, December 22") { frame("day-picked") }
      print(app.debugDescription)
      if go(language == "es" ? "Mostrar este día" : "Show this day") {
        frame("past-home")
        if go("tab.chart") { pages("past-chart", 3) }
        if go("tab.home") { go("home.daySwitch"); go(language == "es" ? "Hoy" : "Today"); go(language == "es" ? "Mostrar este día" : "Show this day") }
      } else { go("card-sheet.close") }
    }
    guard go("tab.home"), go("home.settings") else { return }
    for page in ["notifications", "history", "status"] where go("settings.\(page)") {
      pages("settings-\(page)", 4)
      go("nav.back")
    }
    if go("settings.advanced") {
      for (name, words) in [("configuration", ["Configuration", "Configuración"]), ("jobs", ["Jobs on the server", "Tareas"]),
        ("system", ["System", "Sistema"])] where go(words[language == "es" ? 1 : 0]) {
        pages("settings-\(name)", 4)
        go("nav.back")
      }
    }
  }

  /// iPhone sideways: the chart's tools, and the trading mode page upright.
  func testSidewaysTools() {
    launch(at: Self.demo)
    sleep(6)
    go("tab.chart")
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    if go("Chart tools") { frame("tools") }
    XCUIDevice.shared.orientation = .portrait
  }

  /// iPhone: "Leave open" held too long.
  func testLeaveOpenHeld() {
    launch()
    openSettings()
    tap("settings.botControl")
    find("botControl.stop").press(forDuration: 2)
    let leave = find("botControl.leaveOpen")
    guard leave.waitForExistence(timeout: 8) else { return XCTFail("no question") }
    sleep(3)
    frame("1-question")
    leave.press(forDuration: 1.5)
    frame("2-held")
    sleep(1)
    frame("3-after")
  }
}
