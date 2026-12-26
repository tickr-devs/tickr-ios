import XCTest

/// Pictures of the Chart and Positions for a look at the layout; this branch is never merged.
@MainActor
final class LayoutSweepUITests: XCTestCase {
  private let app = XCUIApplication()
  private var env: [String: String] = [:]

  override func setUp() async throws {
    continueAfterFailure = true
    for name in ["SWEEP_API", "SWEEP_NAME"] { env[name] = ProcessInfo.processInfo.environment[name] }
    XCUIDevice.shared.orientation = .portrait
  }

  private func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
    app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
  }

  private func frame(_ name: String) {
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = "\(env["SWEEP_NAME"] ?? "")-\(name)"
    picture.lifetime = .keepAlways
    add(picture)
  }

  private func launch() {
    app.launchArguments = ["-apiBaseURL", env["SWEEP_API"] ?? "", "-askForNotifications", "NO", "-showTour", "NO",
      "-demoDay", "NO", "-AppleLanguages", (env["SWEEP_NAME"] ?? "").hasPrefix("es") ? "(es)" : "(en)"]
    app.launchEnvironment["OS_ACTIVITY_DT_MODE"] = "NO"
    app.launch()
    let connecting = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'connecting'")).firstMatch
    sleep(8)
    for _ in 0..<30 where connecting.exists { sleep(2) }
    sleep(3)
  }

  private func open(_ tab: String) {
    let button = app.descendants(matching: .any)["tab.\(tab)"].firstMatch
    XCTAssertTrue(button.waitForExistence(timeout: 15), "no tab \(tab)")
    button.tap()
    sleep(5)
  }

  func testWindowed() {
    let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
    settings.launch()
    sleep(3)
    let row = settings.staticTexts["Multitasking & Gestures"].firstMatch
    for _ in 0..<6 where !(row.exists && row.isHittable) { settings.swipeUp(); sleep(1) }
    if row.exists { row.tap() }
    sleep(2)
    let mode = settings.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Windowed Apps'")).firstMatch
    if mode.exists { mode.tap() }
    sleep(2)
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = "settings"
    picture.lifetime = .keepAlways
    add(picture)
    if !mode.exists { print(settings.debugDescription) }
    settings.terminate()
  }

  func testNarrow() {
    launch()
    let window = app.windows.firstMatch.frame
    if window.width > 500 {
      at(window.width - 6, window.height - 6).press(forDuration: 0.4,
        thenDragTo: at(window.width * 0.5, window.height - 40), withVelocity: .slow, thenHoldForDuration: 0.4)
      sleep(3)
    }
    XCTAssertEqual(app.windows.firstMatch.frame.width, 375, accuracy: 1, "the window did not become narrow")
    open("chart")
    frame("chart")
    open("positions")
    frame("positions")
  }

  func testSilent() {
    launch()
    open("activity")
    frame("activity")
    app.swipeUp()
    sleep(2)
    frame("activity-rows")
    notTaken()
    open("home")
    let funnel = app.descendants(matching: .any)["home.funnel"].firstMatch
    for _ in 0..<10 where !(funnel.exists && funnel.isHittable) { app.swipeUp(); sleep(1) }
    app.swipeUp()
    sleep(1)
    funnel.tap()
    sleep(3)
    app.descendants(matching: .any)["home.risk"].firstMatch.tap()
    sleep(4)
    frame("risk")
  }

  func testNotTaken() {
    launch()
    open("activity")
    notTaken()
  }

  private func notTaken() {
    let pane = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Not taken'")).firstMatch
    for _ in 0..<4 where !(pane.exists && pane.isHittable) { app.swipeDown(); sleep(1) }
    pane.tap()
    sleep(4)
    app.swipeUp()
    sleep(2)
    frame("not-taken")
  }

  func testOverview() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    frame("overview")
  }

  private func press(_ label: String) {
    let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ OR identifier == %@", label, label)).firstMatch
    guard button.waitForExistence(timeout: 10) else { return XCTFail("no button \(label)") }
    if button.isHittable { button.tap() } else {
      button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    sleep(4)
  }

  func testWide() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    let middle = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.8))
    let up = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.45))
    for page in ["Overview", "Trades", "Risk", "Model lab", "Chart"] {
      if !app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", page)).firstMatch.exists { continue }
      press(page)
      frame("\(page)-top")
      middle.press(forDuration: 0.05, thenDragTo: up)
      sleep(2)
      frame("\(page)-scrolled")
    }
    press("sidebar-settings")
    press("Advanced")
    frame("advanced")
  }

  func testWideCut() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    sleep(40)
    let middle = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.8))
    middle.press(forDuration: 0.05, thenDragTo: app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.3)))
    sleep(2)
    frame("overview")
    press("sidebar-settings")
    frame("settings")
    press("Advanced")
    frame("advanced")
  }

  /// The Chart of an iPad held upright, where the position card's column is narrowest.
  func testUprightChart() {
    launch()
    let chart = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Chart'")).firstMatch
    if !chart.exists {
      let toggle = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar' OR identifier CONTAINS[c] 'sidebar'")).firstMatch
      if toggle.exists { toggle.tap() } else { print(app.debugDescription) }
      sleep(3)
    }
    press("Chart")
    frame("chart-first")
    if chart.exists { at(app.windows.firstMatch.frame.width - 20, 700).tap(); sleep(3) }
    frame("chart")
    app.swipeUp()
    sleep(2)
    frame("chart-scrolled")
  }

  /// A low, narrow window, as the unfolded iPhone: the day popover before and after a pick, the
  /// Settings sheet's cards, and the end of the Overview.
  func testLowWindow() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    for _ in 0..<2 {
      let window = app.windows.firstMatch.frame
      print("ROOM", window)
      at(window.width - 6, window.height - 6).press(forDuration: 0.4,
        thenDragTo: at(830, 560), withVelocity: .slow, thenHoldForDuration: 0.4)
      sleep(4)
    }
    print("ROOM", app.windows.firstMatch.frame)
    frame("window")
    let day = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pick a recorded' OR label BEGINSWITH 'Elige un día'")).firstMatch
    if day.waitForExistence(timeout: 10) {
      day.tap()
      sleep(3)
      frame("days")
      let last = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'last trading day'")).firstMatch
      if last.exists { last.tap() }
      sleep(3)
      frame("days-picked")
      at(8, 300).tap()
      sleep(2)
    } else { XCTFail("no day button") }
    press("sidebar-settings")
    press("Advanced")
    frame("advanced")
  }

  func testSymbols() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    let stage = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] 'Found' OR label BEGINSWITH[c] 'Fast mover'"))
    print("ROOM", stage.allElementsBoundByIndex.map { "\($0.elementType.rawValue) \($0.label) \($0.frame)" })
    let found = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Found'")).firstMatch
    if found.exists { found.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap() }
    sleep(5)
    frame("symbols")
    let field = app.textFields.firstMatch
    print("ROOM", field.frame)
    // Above the text's own line, in the box's padding or just over it.
    field.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: -9)).tap()
    sleep(1)
    app.typeText("q")
    XCTAssertEqual(field.value as? String, "q", "a tap on the box's edge starts typing")
    sleep(2)
    frame("symbols-search")
  }

  /// The day popover in a full window, and the Settings sheet's Advanced page.
  func testTall() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    let day = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pick a recorded' OR label BEGINSWITH 'Elige un día'")).firstMatch
    if day.waitForExistence(timeout: 10) {
      day.tap()
      sleep(3)
      frame("days")
      at(8, 300).tap()
      sleep(2)
    } else { XCTFail("no day button") }
    press("sidebar-settings")
    press((env["SWEEP_NAME"] ?? "").hasPrefix("es") ? "Avanzado" : "Advanced")
    frame("advanced")
  }

  /// The iPhone's Symbols: a tap on the search capsule's glass starts typing.
  /// The Lab's replay calendar in a low window: its popover opens from inside a scroll view.
  func testLabDays() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    press("Model lab")
    let window = app.windows.firstMatch.frame
    at(window.width - 6, window.height - 6).press(forDuration: 0.4,
      thenDragTo: at(975, 640), withVelocity: .slow, thenHoldForDuration: 0.4)
    sleep(4)
    print("ROOM", app.windows.firstMatch.frame)
    let one = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'One day'")).firstMatch
    for _ in 0..<12 where !(one.exists && one.isHittable) { app.swipeUp(velocity: .slow); sleep(1) }
    frame("lab")
    guard one.exists else { print("ROOM", app.buttons.allElementsBoundByIndex.map(\.label)); return XCTFail("no One day") }
    one.tap()
    sleep(2)
    frame("lab-one-day")
    press("Day")
    frame("lab-days")
    let day = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Dec 22'")).firstMatch
    if day.exists { day.tap(); sleep(3) }
    frame("lab-days-picked")
  }

  /// Each screen with its data, then again without a link.
  func testLostLinkWide() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    let began = Date.now
    func symbols() {
      let found = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'Found'")).firstMatch
      if found.exists { found.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).tap() }
      sleep(4)
    }
    press("Risk & balance"); frame("risk-1")
    press("Trades & days"); frame("trades-1")
    press("Overview"); symbols(); frame("symbols-1")
    print("ROOM", Date.now.timeIntervalSince(began))
    sleep(UInt32(max(1, 185 - Date.now.timeIntervalSince(began))))
    frame("symbols-2")
    press("Trades & days"); frame("trades-2")
    press("Risk & balance"); frame("risk-2")
  }

  private func lostLink(_ button: String) {
    launch()
    let began = Date.now
    app.buttons["home.funnel"].firstMatch.tap()
    sleep(4)
    let row = app.buttons[button].firstMatch
    guard row.waitForExistence(timeout: 10) else {
      print("ROOM", app.buttons.allElementsBoundByIndex.map(\.identifier))
      return XCTFail("no \(button)")
    }
    row.tap()
    sleep(5)
    frame("1")
    app.swipeUp(velocity: .slow); sleep(2)
    frame("1-low")
    print("ROOM", Date.now.timeIntervalSince(began))
    sleep(UInt32(max(1, 185 - Date.now.timeIntervalSince(began))))
    frame("2-low")
    app.swipeDown(velocity: .slow); sleep(2)
    frame("2")
  }

  func testLostLinkRisk() { lostLink("home.risk") }
  func testLostLinkSymbols() { lostLink("funnel.stage") }

  func testDaySheet() {
    launch()
    press("home.daySwitch")
    frame("sheet")
    let last = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'last trading day' OR label BEGINSWITH[c] 'último día'")).firstMatch
    last.tap()
    sleep(3)
    frame("sheet-picked")
    app.swipeDown(velocity: .slow)
    sleep(2)
    frame("sheet-top")
  }

  func testTitles() {
    let es = (env["SWEEP_NAME"] ?? "").hasPrefix("es")
    launch()
    press("home.settings")
    frame("settings")
    press("settings.history")
    frame("history")
    press("nav.back")
    press("settings.advanced")
    press(es ? "Trabajos" : "Jobs")
    frame("jobs")
    app.swipeUp()
    sleep(2)
    frame("jobs-scrolled")
  }

  func testSearch() {
    launch()
    app.buttons["home.funnel"].firstMatch.tap()
    sleep(4)
    let found = app.buttons["funnel.stage"].firstMatch
    guard found.waitForExistence(timeout: 10) else {
      print("ROOM", app.buttons.allElementsBoundByIndex.map(\.label))
      return XCTFail("no Found")
    }
    found.tap()
    sleep(4)
    let field = app.textFields.firstMatch
    print("ROOM", field.frame)
    at(field.frame.minX + 22, field.frame.maxY - 5).tap()
    sleep(1)
    frame("search-tapped")
    app.typeText("q")
    XCTAssertEqual((field.value as? String)?.uppercased(), "Q", "a tap on the glass starts typing")
    frame("search")
  }

  func testOverviewLine() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    frame("overview")
  }

  func testDaysLow() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    let window = app.windows.firstMatch.frame
    at(window.width - 6, window.height - 6).press(forDuration: 0.4,
      thenDragTo: at(975, 640), withVelocity: .slow, thenHoldForDuration: 0.4)
    sleep(4)
    press("Pick a recorded")
    frame("days")
    let last = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'last trading day'")).firstMatch
    last.tap()
    sleep(3)
    frame("days-picked")
  }

  /// A window about as wide as an unfolded iPhone: a pick in the day popover, then Settings › Advanced.
  func testNarrowWindow() {
    let es = (env["SWEEP_NAME"] ?? "").hasPrefix("es")
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    let window = app.windows.firstMatch.frame
    if window.width > 1000 {
      at(window.width - 6, window.height - 6).press(forDuration: 0.4,
        thenDragTo: at(975, 640), withVelocity: .slow, thenHoldForDuration: 0.4)
      sleep(4)
    }
    print("ROOM", app.windows.firstMatch.frame)
    frame("window")
    press(es ? "Ajustes" : "Settings")
    press(es ? "Avanzado" : "Advanced")
    sleep(6)
    frame("advanced")
    let valid = app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] 'valid' OR label ==[c] 'válido' OR label ==[c] 'válida'")).firstMatch
    print("ROOM valid", valid.waitForExistence(timeout: 90))
    let small = app.windows.firstMatch.frame
    for _ in 0..<2 {
      at(small.width * 0.65, small.height * 0.8).press(forDuration: 0.05, thenDragTo: at(small.width * 0.65, small.height * 0.3))
      sleep(2)
    }
    frame("advanced-card")
    if window.width > 0 { return }
    let day = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Pick a recorded' OR label BEGINSWITH 'Elige un día'")).firstMatch
    if day.waitForExistence(timeout: 10) {
      day.tap()
      sleep(4)
      frame("days")
      let last = app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] 'last trading day' OR label BEGINSWITH[c] 'último día'")).firstMatch
      if last.exists { last.tap() } else { XCTFail("no last day") }
      sleep(3)
      frame("days-picked")
      at(8, 300).tap()
      sleep(2)
    } else { XCTFail("no day button") }
    press("sidebar-settings")
    press(es ? "Avanzado" : "Advanced")
    sleep(6)
    frame("advanced")
  }

  func testLab() {
    XCUIDevice.shared.orientation = .landscapeLeft
    launch()
    press("Model lab")
    frame("lab")
  }

  func testClosing() {
    launch()
    open("positions")
    frame("closing")
  }

  func testHome() {
    launch()
    frame("home")
    app.swipeUp()
    sleep(2)
    frame("home-scrolled")
  }

  func testConfiguration() {
    launch()
    press("home.settings")
    press("Advanced")
    press("Configuration")
    frame("configuration")
    app.swipeUp()
    sleep(2)
    frame("configuration-scrolled")
  }

  private func tour(_ turn: UIDeviceOrientation) {
    XCUIDevice.shared.orientation = turn
    app.launchArguments = ["-apiBaseURL", env["SWEEP_API"] ?? "", "-askForNotifications", "NO", "-showTour", "YES",
      "-tourSeen", "NO", "-demoDay", "NO", "-AppleLanguages", (env["SWEEP_NAME"] ?? "").hasPrefix("es") ? "(es)" : "(en)"]
    app.launch()
    let next = app.buttons["Next"].firstMatch
    XCTAssertTrue(next.waitForExistence(timeout: 30), "no tour")
    sleep(5)
    for tip in 1...7 {
      let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
      picture.name = "\(env["SWEEP_NAME"] ?? "")-tip\(tip)"
      picture.lifetime = .keepAlways
      add(picture)
      next.tap()
      sleep(4)
    }
  }

  func testTourUpright() { tour(.portrait) }
  func testTourSideways() { tour(.landscapeLeft) }
}
