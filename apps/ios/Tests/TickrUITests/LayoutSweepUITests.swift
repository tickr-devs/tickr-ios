import Foundation
import UIKit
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
  private func tell(_ query: String, of name: String? = nil, port: Int = 8811) {
    var input: InputStream?
    var output: OutputStream?
    Stream.getStreamsToHost(withName: "127.0.0.1", port: port, inputStream: &input, outputStream: &output)
    guard let input, let output else { return XCTFail("no way to the pretend bot") }
    input.open()
    output.open()
    let ask = Array("GET /\(name ?? session)/__ctl?\(query) HTTP/1.1\r\nHost: 127.0.0.1\r\nConnection: close\r\n\r\n".utf8)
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

  /// Where the named elements stand, from one reading of the whole screen: a reading takes seconds.
  private func place(_ names: [String]) {
    guard let screen = try? app.snapshot() else { return say("no reading of the screen") }
    var open: [any XCUIElementSnapshot] = [screen]
    var found: [String: any XCUIElementSnapshot] = [:]
    while let element = open.popLast() {
      for name in names where found[name] == nil && (element.identifier == name || element.label.hasPrefix(name)) {
        found[name] = element
      }
      open.append(contentsOf: element.children.reversed())
    }
    for name in names {
      guard let element = found[name] else { continue }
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

  @discardableResult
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

  // MARK: - the words of the command buttons, against `.github/frames/words.py`

  private static let wordsPort = 8795
  /// The runner is an iPhone app, so on the iPad its own idiom says phone.
  private var pad: Bool { ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"]?.hasPrefix("iPad") == true }
  private func word(_ english: String, _ spanish: String) -> String { language == "es" ? spanish : english }

  /// A new start of the app against the state `start`, as its own pretend bot.
  private func words(_ step: Int, _ start: String, largest: Bool = false) {
    app.terminate()
    launch(at: "http://127.0.0.1:\(Self.wordsPort)/\(session)-\(step)/\(start)",
      largest ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"] : [])
    sleep(6)
  }

  private func cut(_ step: Int, _ how: String) {
    tell("cut=\(how)", of: "\(session)-\(step)", port: Self.wordsPort)
  }

  /// The button whose label or id begins with one of `names`, scrolled into the middle of the screen.
  private func button(_ names: [String]) -> XCUIElement? {
    for name in names {
      let element = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label BEGINSWITH %@", name, name)).firstMatch
      guard element.waitForExistence(timeout: name == names.last ? 30 : 6) else { continue }
      for _ in 0..<8 where !element.isHittable || element.frame.maxY > app.frame.height * 0.8 {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)))
        sleep(1)
      }
      return element
    }
    say("MISS \(names)")
    print(app.debugDescription)
    return nil
  }

  private func hold(_ names: [String]) {
    guard let found = button(names) else { return }
    sleep(2)
    found.press(forDuration: 2.2)
    say("held \(names[0])")
  }

  private var stopNames: [String] { ["botControl.stop", word("Stop the bot", "Detener el bot")] }
  private var pauseNames: [String] { ["botControl.entries", word("Pause new entries", "Pausar nuevas entradas")] }

  /// Where Pause and Stop stand: the Bot card of the iPad's Overview, the bot sheet of the iPhone.
  private func openBot() {
    if pad {
      _ = button(stopNames)
    } else {
      go("home.settings")
      go("settings.status")
      go("settings.botControl")
    }
    sleep(2)
  }

  private func openPosition() { if !pad { go("tab.positions") } }

  /// `name` now and after each of the waits, in seconds.
  private func follow(_ name: String, _ waits: [UInt32]) {
    frame("\(name)-0")
    for (place, wait) in waits.enumerated() {
      sleep(wait)
      frame("\(name)-\(place + 1)")
    }
  }

  private func closeOne(_ step: Int, _ start: String, largest: Bool = false) {
    words(step, start, largest: largest)
    openPosition()
    hold([word("Close MVLD", "Cerrar MVLD")])
    follow("\(step)-close", start == "stuck" ? [6, 5] : [2, 4, 4, 5])
    if !pad { go("tab.home"); frame("\(step)-home") } else { app.swipeDown(); app.swipeDown(); frame("\(step)-home") }
  }

  private func closeAll(_ largest: Bool = false) {
    words(9, "open", largest: largest)
    openPosition()
    hold([word("Close all", "Cerrar las")])
    follow("9-all", [6, 5, 2, 2, 2, 3])
    if !pad { go("tab.home"); frame("9-home") }
  }

  private func soldByHand(_ largest: Bool = false) {
    words(10, "gone", largest: largest)
    openPosition()
    pages("10-gone", largest ? 4 : 2)
    guard let no = button([word("I did not sell it", "No la vendí")]) else { return }
    frame("10-question")
    no.tap()
    sleep(3)
    frame("10-no")
    if let again = button([word("Ask again", "Preguntar de nuevo")]) { again.tap(); sleep(2) }
    hold([word("I sold it", "La vendí")])
    follow("10-yes", [3, 4])
  }

  func testWords() {
    // The iPhone's other steps are filmed: only the closes are left there.
    guard pad else { return closes() }
    words(1, "flat")
    openBot()
    frame("1-flat")
    words(2, "open")
    openBot()
    frame("2-open")
    hold(stopNames)
    sleep(2)
    frame("8-question")
    let cancel = app.buttons.matching(NSPredicate(format: "identifier == 'botControl.cancel' OR label == %@",
      word("Cancel", "Cancelar")))
    if let last = cancel.allElementsBoundByIndex.last(where: { $0.isHittable }) { last.tap() } else { say("MISS cancel") }
    sleep(3)
    frame("8-after-cancel")
    words(3, "open")
    openBot()
    hold(stopNames)
    sleep(3)
    go(word("Leave open", "Dejar abierta"))
    follow("3-leave", [4, 5, 6])
    print(app.debugDescription)
    if !pad {
      app.swipeDown(velocity: .fast)
      sleep(2)
      frame("3-settings")
      print(app.debugDescription)
    }
    app.terminate()
    app.launch()
    sleep(8)
    frame("3-home")
    words(4, "open")
    openBot()
    if let pause = button(pauseNames) {
      cut(4, "now")
      pause.tap()
      follow("4-pause", [2, 5])
    }
    words(41, "open")
    openBot()
    hold(stopNames)
    sleep(3)
    cut(41, "now")
    go(word("Leave open", "Dejar abierta"))
    follow("4-stop", [4])
    words(5, "open")
    openBot()
    if let pause = button(pauseNames) {
      cut(5, "post")
      pause.tap()
      follow("5-lost", [2, 5])
      cut(5, "no")
      follow("5-back", [8])
    }
    // The iPad's closes are filmed.
    soldByHand()
  }

  private func closes() {
    closeOne(6, "open")
    closeOne(7, "stuck")
    closeAll()
  }

  func testWordsLargest() {
    closeOne(6, "open", largest: true)
    closeOne(7, "stuck", largest: true)
    if pad { closeAll(true); soldByHand(true) }
  }

  // MARK: - the sign-in's fields and its second step, against `.github/frames/signin_stub.py`

  private func focus(_ name: String) {
    let fields = app.textFields.allElementsBoundByIndex + app.secureTextFields.allElementsBoundByIndex
    for field in fields {
      let typing = (field.value(forKey: "hasKeyboardFocus") as? Bool) == true
      print("FOCUS \(name) '\(field.label)' '\(field.placeholderValue ?? "")' typing \(typing) at \(field.frame)")
    }
    print("KEYBOARD \(name) \(app.keyboards.firstMatch.exists) at \(app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame : .zero)")
    frame(name)
  }

  /// A tap on the symbol tile, never on the text. The email's element is its whole box, the password's only
  /// the text beside the tile.
  private func tapTile(of field: XCUIElement) {
    let box = field.frame
    app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: box.minX + (box.height > 40 ? 26 : -26), dy: box.midY)).tap()
    sleep(3)
  }

  /// What the shown password field holds: made-up words of this test.
  private func sayPassword(_ moment: String) {
    let text = app.textFields.element(boundBy: 1).value as? String
    say("PASSWORD \(moment) '\(text ?? "")'")
  }

  private func tapEye() {
    let names = language == "es" ? ["Mostrar contraseña", "Ocultar contraseña"] : ["Show password", "Hide password"]
    let eye = app.buttons.matching(NSPredicate(format: "label IN %@", names)).firstMatch
    guard eye.waitForExistence(timeout: 5) else { say("MISS eye"); return print(app.debugDescription) }
    eye.tap()
    sleep(2)
  }

  /// Made-up words only: the app's two addresses are the stub and a name that leads nowhere.
  func testSignInFields() {
    app.launchArguments = ["-askForNotifications", "NO", "-showTour", "NO", "-demoDay", "NO", "-AppleLanguages", "(\(language))"]
    app.launch()
    began = Date()
    let email = app.textFields.firstMatch
    guard email.waitForExistence(timeout: 60) else { print(app.debugDescription); return XCTFail("no sign-in") }
    sleep(6)
    focus("1-start")
    tapTile(of: email)
    focus("2-email-tile")
    app.typeText("look@example.invalid")
    let password = app.secureTextFields.firstMatch
    tapTile(of: password)
    focus("3-password-tile")
    app.typeText("made-up")
    // Shown, two characters more, hidden, one more, shown: "made-up", "ab", "c" must all stay.
    for (step, more) in [("4-shown", "ab"), ("5-hidden", "c"), ("6-shown", "")] {
      tapEye()
      focus(step)
      if !app.keyboards.firstMatch.exists {
        say("the eye closed the keyboard at \(step)")
        tapTile(of: app.secureTextFields.firstMatch.exists ? app.secureTextFields.firstMatch : app.textFields.element(boundBy: 1))
      }
      if !more.isEmpty { app.typeText(more); sleep(1); focus(step + "-typed") }
    }
    sayPassword("after c")
    // Hidden again and tapped again, one more character.
    tapEye()
    app.secureTextFields.firstMatch.tap()
    sleep(1)
    app.typeText("d")
    tapEye()
    focus("6-shown-after-tap")
    sayPassword("after d")
    // Hidden again and three characters at once.
    tapEye()
    app.typeText("abc")
    tapEye()
    focus("6-shown-after-abc")
    sayPassword("after abc")
    // Hidden again, a delete takes one character only.
    tapEye()
    app.typeText(XCUIKeyboardKey.delete.rawValue)
    tapEye()
    focus("6-shown-after-delete")
    sayPassword("after delete")
    // Emptied by a delete, then typed anew: nothing old may come back.
    let shown = app.textFields.element(boundBy: 1)
    if (shown.value as? String) != shown.placeholderValue { shown.tap(); app.typeText("\(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 14))old") } else { app.typeText("old") }
    tapEye()
    app.typeText(XCUIKeyboardKey.delete.rawValue)
    sleep(1)
    app.typeText("new")
    tapEye()
    focus("6-shown-after-anew")
    sayPassword("after old, delete, new")
    // One letter, shown, hidden, the same letter: both must stay.
    app.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 14))
    tapEye()
    app.typeText("a")
    tapEye()
    tapEye()
    app.typeText("a")
    tapEye()
    focus("6-shown-after-a-a")
    sayPassword("after a, eye, eye, a")
    // The keyboard goes away: by a scroll, else by a tap on the title.
    app.swipeDown()
    sleep(2)
    say("keyboard after a scroll \(app.keyboards.firstMatch.exists)")
    if app.keyboards.firstMatch.exists {
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.09)).tap()
      sleep(2)
      say("keyboard after a tap outside \(app.keyboards.firstMatch.exists)")
    }
    focus("6-without-keyboard")
    if !app.keyboards.firstMatch.exists { tapTile(of: app.textFields.element(boundBy: 1)) }
    // The other field with the keyboard up: it stays in view.
    app.textFields.firstMatch.tap()
    sleep(2)
    focus("6-email-again")
    tapTile(of: app.textFields.element(boundBy: 1))
    // Never an empty password: the second step must open.
    app.typeText("x")
    app.typeText("\n")
    sleep(6)
    focus("7-second-step")
    print(app.debugDescription)
    // Back: the strip with the server's state returns.
    let backs = app.buttons.matching(NSPredicate(format: "label IN {'Sign In', 'Iniciar sesión'}")).allElementsBoundByIndex
    guard let back = backs.min(by: { $0.frame.minY < $1.frame.minY }) else { return say("MISS back") }
    back.tap()
    for step in 1...3 { sleep(2); focus("8-back-\(step)") }
  }

  // MARK: - screens without a link to the bot, against `.github/frames/link_server.py`

  private var linkSession = ""

  private func linkStart(_ name: String, _ size: String? = nil, start: String = "open") {
    linkSession = "\(session)-\(name)"
    app.terminate()
    launch(at: "http://127.0.0.1:\(Self.wordsPort)/\(linkSession)/\(start)", size.map { ["-UIPreferredContentSizeCategoryName", $0] } ?? [])
    sleep(8)
  }

  /// Switches the running bot: silent, down, unknown, nostop, up; or gives it a command as another device would.
  private func turn(_ how: String, _ path: String? = nil, _ body: String = "") {
    var input: InputStream?
    var output: OutputStream?
    Stream.getStreamsToHost(withName: "127.0.0.1", port: Self.wordsPort, inputStream: &input, outputStream: &output)
    guard let input, let output else { return XCTFail("no way to the pretend bot") }
    input.open()
    output.open()
    let line = path.map { "POST /\(linkSession)/open/\($0) HTTP/1.1" } ?? "GET /\(linkSession)/__\(how) HTTP/1.1"
    let ask = Array("\(line)\r\nHost: 127.0.0.1\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)".utf8)
    XCTAssertEqual(output.write(ask, maxLength: ask.count), ask.count)
    var answer = [UInt8](repeating: 0, count: 512)
    XCTAssertGreaterThan(input.read(&answer, maxLength: answer.count), 0, "the pretend bot did not answer")
    input.close()
    output.close()
    say("bot \(how)")
  }

  /// A frame and where the page's parts stand.
  private func linkFrame(_ name: String) {
    frame(name)
    place(["Close MVLD", "Cerrar MVLD", "Close all", "Cerrar las", "MVLD", "botDown.pill", "connection-state", "No connection", "Sin conexión",
      "Connecting", "Conectando", "Pause new entries", "Pausar nuevas", "Stop the bot", "Detener el bot"])
  }

  /// Before, silent, up again, connecting, no connection, up again.
  private func linkStates(_ name: String, _ others: [String] = []) {
    linkFrame("\(name)-0-up")
    turn("silent")
    sleep(7)
    linkFrame("\(name)-1-silent")
    for other in others {
      turn("up")
      sleep(7)
      turn(other)
      sleep(7)
      linkFrame("\(name)-1-\(other)")
    }
    turn("up")
    sleep(8)
    linkFrame("\(name)-2-up")
    turn("down")
    sleep(4)
    linkFrame("\(name)-3-connecting")
    sleep(40)
    linkFrame("\(name)-4-down")
    turn("up")
    sleep(20)
    linkFrame("\(name)-5-up")
  }

  func testLinkPhone() {
    linkStart("a")
    go("home.settings")
    linkStates("settings")
    go("settings.status")
    linkStates("status")
    go("settings.botControl")
    linkFrame("status-6-stop")
    testLinkPhoneRest()
  }

  func testLinkPhoneRest() {
    testLinkPositions()
    testLinkPages()
  }

  func testLinkPositions() {
    linkStart("b")
    go("tab.positions")
    linkStates("positions")
    turn("silent")
    sleep(7)
    if go("botDown.pill") { linkFrame("positions-6-pill-opened") }
    turn("up")
    sleep(8)
    go("tab.positions")
    turn("down")
    sleep(45)
    if go("connection-state") || go("No connection") || go("Sin conexión") {
      linkFrame("positions-7-sheet")
      print(app.debugDescription)
      turn("up")
      for step in 0..<6 { frame("positions-8-sheet-\(step)"); sleep(2) }
    } else {
      print(app.debugDescription)
      turn("up")
      sleep(10)
    }

    linkStart("c")
    go("tab.positions")
    app.swipeUp()
    sleep(2)
    linkStates("scrolled")
  }

  func testLinkPages() {
    linkStart("d")
    go("tab.activity")
    linkStates("activity", ["nostop"])
    go("tab.lab")
    linkStates("lab", ["nostop"])
    go("tab.home")
    linkStates("home", ["nostop"])
    if go("home.funnel"), go("home.risk") { linkStates("risk"); go("nav.back") }
    if go("home.funnel"), go("funnel.stage") { linkStates("symbols") }
  }

  /// Risk from the funnel's sheet, and Lab again and again: the title must not stand twice when the
  /// message leaves the bar.
  func testLinkRiskAndLab() {
    linkStart("r")
    if go("home.funnel"), go("home.risk") { linkStates("risk"); go("nav.back") }
    go("tab.lab")
    linkStates("lab", ["nostop"])
    // The title folds into the bar and out of it, first with an empty bar, then beside a message.
    app.swipeUp(velocity: .slow)
    sleep(3)
    linkFrame("lab-6-scrolled")
    app.swipeDown()
    app.swipeDown()
    sleep(3)
    linkFrame("lab-6-back")
    turn("silent")
    sleep(7)
    app.swipeUp(velocity: .slow)
    sleep(3)
    linkFrame("lab-7-silent-scrolled")
    turn("up")
    sleep(8)
    linkFrame("lab-7-up-scrolled")
    app.swipeDown()
    app.swipeDown()
    sleep(3)
    linkFrame("lab-7-back")
    // On its side the bar holds the title at all times.
    turn("silent")
    sleep(7)
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    linkFrame("lab-8-sideways-silent")
    turn("up")
    sleep(8)
    linkFrame("lab-8-sideways-up")
    turn("silent")
    sleep(7)
    turn("up")
    sleep(8)
    linkFrame("lab-8-sideways-up-again")
    XCUIDevice.shared.orientation = .portrait
    sleep(4)
    linkFrame("lab-9-upright")
    linkStates("lab-again", ["nostop"])
  }

  /// The Connection sheet closes by itself once the link is back, from the message on the page and
  /// from the one in the bar.
  func testLinkSheetCloses() {
    for (name, size) in [("page", "UICTContentSizeCategoryXXXL"), ("bar", nil)] as [(String, String?)] {
      linkStart("s\(name)", size)
      go("tab.positions")
      turn("down")
      sleep(45)
      linkFrame("\(name)-0-down")
      guard go("connection-state") || go("No connection") || go("Sin conexión") else {
        print(app.debugDescription)
        turn("up")
        continue
      }
      linkFrame("\(name)-1-sheet")
      turn("up")
      say("bot up under the sheet")
      // The next try may be 30 seconds away.
      for step in 100..<200 {
        frame("\(name)-2-up-\(step)")
        usleep(250_000)
      }
      linkFrame("\(name)-3-after")
    }
  }

  /// Settings' message on the page at an accessibility size and in the bar at the default one; Lab's
  /// title after a scroll of its own height.
  func testLinkSettingsAndSmallScroll() {
    linkStart("sl", "UICTContentSizeCategoryAccessibilityL")
    if go("home.settings") { linkStates("settings-large") }
    linkStart("sd")
    if go("home.settings") { linkStates("settings-default") }
    linkStart("ls")
    go("tab.lab")
    turn("silent")
    sleep(7)
    linkFrame("lab-0-silent")
    turn("up")
    sleep(8)
    linkFrame("lab-1-up")
    for points in [45.0, 60.0, 80.0] {
      let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7))
      from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -points)),
        withVelocity: .slow, thenHoldForDuration: 0.5)
      sleep(2)
      linkFrame("lab-2-drag-\(Int(points))")
      app.swipeDown()
      app.swipeDown()
      sleep(3)
      linkFrame("lab-3-back-\(Int(points))")
    }
  }

  /// The larger text sizes, and the phone on its side.
  func testLinkSizes() {
    linkStart("x", "UICTContentSizeCategoryXXXL")
    go("tab.positions")
    linkStates("xxxl")
    linkStart("y", "UICTContentSizeCategoryAccessibilityXXXL")
    go("tab.positions")
    linkStates("largest")
    linkStart("z")
    go("tab.positions")
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    linkStates("sideways")
    XCUIDevice.shared.orientation = .portrait
  }

  /// Positions only: the narrowest phone.
  func testLinkNarrow() {
    linkStart("n")
    go("tab.positions")
    linkStates("narrow")
  }

  /// The RISK ring: open, silent, paused, stopped, and stopped for so long that its status is old; then no connection.
  func testLinkRing() {
    linkStart("g")
    linkFrame("ring-0-open")
    turn("silent")
    sleep(7)
    linkFrame("ring-1-silent")
    turn("up")
    sleep(8)
    turn("pause", "commands/entry-stop", "{\"state\":\"on\"}")
    sleep(8)
    linkFrame("ring-2-paused")
    turn("stop", "commands/stop-bot", "{\"mode\":\"leave_open\"}")
    sleep(18)
    linkFrame("ring-3-stopped")
    sleep(32)
    linkFrame("ring-4-stopped-old")
    linkStart("h")
    linkStates("front")
  }

  /// Home's funnel and its sheet once a stopped bot's status is old.
  func testOldStop() {
    linkStart("s")
    turn("stop", "commands/stop-bot", "{\"mode\":\"leave_open\"}")
    sleep(60)
    app.swipeUp()
    sleep(2)
    frame("home")
    if go("home.funnel") {
      sleep(2)
      frame("sheet")
      app.swipeUp()
      sleep(1)
      frame("sheet-1")
    } else { print(app.debugDescription) }
  }

  /// Overview before and after the bot falls silent, twice: its waiting words come and go.
  func testSilentPad() {
    linkStart("m")
    for round in 1...2 {
      sleep(8)
      linkFrame("round\(round)-up")
      turn("silent")
      sleep(7)
      linkFrame("round\(round)-silent")
      turn("up")
    }
  }

  /// Entries blocked by a lost stop, at the largest text, and the RISK ring of a bot stopped for long.
  func testBlockedLargest() {
    linkStart("k", "UICTContentSizeCategoryAccessibilityXXXL")
    turn("nostop")
    sleep(8)
    pages("blocked", 3)
    linkStart("l")
    turn("stop", "commands/stop-bot", "{\"mode\":\"leave_open\"}")
    sleep(50)
    pages("stopped-old", 3)
  }

  /// The session card with extended hours traded, then with the regular session only.
  func testHours() {
    for day in ["hours-all", "hours-day"] {
      linkStart(day)
      if pad {
        guard section("overview") else { continue }
        let gear = app.buttons.matching(NSPredicate(format: "identifier == 'sidebar-settings' OR label IN %@",
          ["Settings", "Configuración", "Ajustes"])).firstMatch
        guard gear.waitForExistence(timeout: 5) else { say("MISS gear"); print(app.debugDescription); continue }
        gear.tap()
        sleep(3)
        for tab in ["status", "trading"] where go("settings-tab-\(tab)") { pages("\(day)-\(tab)", 3) }
      } else if go("home.settings"), go("settings.status") {
        pages("\(day)-status", 3)
      }
    }
    print(app.debugDescription)
  }

  /// The chart opened again while its reads fail after a wait, with the symbols of the whole-screen chart open meanwhile.
  func testChartCut() {
    linkStart("chart")
    let chart = { self.pad ? self.section("chart") : self.go("tab.chart") }
    guard chart() else { print(app.debugDescription); return }
    sleep(5)
    if pad {
      frame("cut-0-whole")
      for _ in 0..<3 { go(word("Zoom In", "Ampliar")) }
    }
    frame("cut-1-open")
    if pad { _ = section("overview") } else { go("tab.home") }
    turn("nochart")
    guard chart() else { return }
    frame("cut-2-again")
    if !pad {
      XCUIDevice.shared.orientation = .landscapeLeft
      sleep(3)
      go("chart.full.symbol")
      frame("cut-3-symbols")
    }
    for wait in 1...4 {
      sleep(8)
      frame("cut-4-after-\(wait * 8)")
    }
    print(app.debugDescription)
    let close = app.buttons["card-sheet.close"].firstMatch
    if close.exists { close.tap() }
    XCUIDevice.shared.orientation = .portrait
    sleep(4)
    frame("cut-5-upright")
    turn("up")
    sleep(12)
    frame("cut-6-back")
    // The same with a second chart beside the first.
    guard pad, go(word("Chart tools", "Herramientas del gráfico")), go("chart.two.open") else { return }
    let sheet = app.buttons["card-sheet.close"].firstMatch
    if sheet.exists { sheet.tap() }
    sleep(12)
    frame("two-1-open")
    _ = section("overview")
    turn("nochart")
    guard section("chart") else { return }
    frame("two-2-again")
    sleep(26)
    frame("two-3-after")
    turn("up")
    sleep(12)
    frame("two-4-back")
  }

  /// The iPhone's zoom after another tab, over the day and over a longer period; the newest candles beside the
  /// whole-screen button; another symbol opens on the whole range.
  func testZoomStays() {
    linkStart("stays")
    guard go("tab.chart") else { return }
    sleep(6)
    let plot = { (x: CGFloat) in self.app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.42)) }
    for (name, period) in [("day", ""), ("week", word("Week", "Semana"))] {
      if !period.isEmpty { go(period); sleep(4) }
      frame("\(name)-0-whole")
      app.pinch(withScale: 2.5, velocity: 2)
      sleep(2)
      frame("\(name)-1-pinched")
      for _ in 0..<4 { plot(0.7).press(forDuration: 0.05, thenDragTo: plot(0.1)) }
      sleep(3)
      frame("\(name)-2-newest")
      go("tab.positions")
      go("tab.chart")
      sleep(4)
      frame("\(name)-3-returned")
    }
    go("QRTZ")
    sleep(5)
    frame("symbol-4-another")
    // Settings opened for the first time while the jobs cannot be read.
    linkStart("jobs")
    turn("nojobs")
    app.terminate()
    launch(at: "http://127.0.0.1:\(Self.wordsPort)/\(linkSession)/open")
    sleep(8)
    if go("home.settings"), go("settings.status") { pages("jobs-status", 3) }
  }

  /// The screens that show a position's stop, with the bot answering and silent; Risk without a link too.
  func testSilentStops() {
    linkStart("stops")
    for state in ["up", "silent"] {
      if state == "silent" {
        turn(state)
        sleep(9)
      }
      if pad {
        for name in ["overview", "chart", "trades", "risk"] where section(name) { pages("\(state)-\(name)", 3) }
        continue
      }
      if go("tab.positions") {
        pages("\(state)-positions", 3)
        if go(word("How it was protected", "Cómo se protegió")) {
          pages("\(state)-how", 3)
          let close = app.buttons["card-sheet.close"].firstMatch
          if close.exists { close.tap(); sleep(2) }
        }
      }
      if go("tab.home"), go("home.funnel"), go("home.risk") {
        pages("\(state)-risk", 2)
        if state == "silent" { tapAlarm("silent-risk") } else { go("nav.back") }
      }
    }
    if pad {
      turn("up")
      sleep(9)
      turn("down")
      sleep(45)
      pages("down-risk", 3)
    } else {
      linkStart("large", "UICTContentSizeCategoryAccessibilityXXXL")
      turn("silent")
      sleep(9)
      if go("home.funnel"), go("home.risk") {
        frame("large-risk")
        tapAlarm("large-risk")
      }
    }
    print(app.debugDescription)
  }

  /// The dots of the stop and of the broker's last read: with the bot answering, after a failed read, without a link and
  /// silent; the iPad also shows the chart's column at the larger text sizes and the broker check before the jobs answer.
  func testReadDots() {
    linkStart("dots")
    let states: [(String, UInt32)] = [("up", 9), ("nostatus", 9), ("up", 9), ("down", 5), ("up", 14), ("silent", 9)]
    for (step, (state, wait)) in states.enumerated() {
      if step > 0 { turn(state); sleep(wait) }
      if step == 2 || step == 4 { continue }
      if pad {
        guard section("overview") else { return }
        pages("\(state)-overview", 2)
        if state != "up", state != "silent" { sleep(30); frame("\(state)-overview-later") }
        if state == "nostatus" || state == "silent", section("chart") { frame("\(state)-chart") }
        continue
      }
      go("tab.home")
      pages("\(state)-home", 2)
      if state != "up", state != "silent" { sleep(30); frame("\(state)-home-later") }
      if go("tab.positions") {
        pages("\(state)-positions", 2)
        if go(word("How it was protected", "Cómo se protegió")) {
          pages("\(state)-how", 2)
          let close = app.buttons["card-sheet.close"].firstMatch
          if close.exists { close.tap(); sleep(2) }
        }
      }
    }
    if pad {
      for (name, size) in [("xxxl", "UICTContentSizeCategoryXXXL"), ("access", "UICTContentSizeCategoryAccessibilityM")] {
        linkStart(name, size)
        frame("\(name)-start")
        guard section("chart") || go("tab.chart") else { continue }
        pages("\(name)-chart", 2)
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(4)
        frame("\(name)-chart-sideways")
        XCUIDevice.shared.orientation = .portrait
        sleep(3)
      }
      linkStart("late")
      if section("risk") { frame("late-risk-0"); sleep(25); frame("late-risk-1") }
    } else {
      go("tab.home")
      if go("home.settings"), go("settings.status") { pages("silent-status", 3) }
    }
    print(app.debugDescription)
  }

  /// The iPad's Overview after a failed read and without a link; its Risk before the limits are read and when they cannot be.
  func testOldMatch() {
    linkStart("match")
    for (state, wait) in [("nostatus", UInt32(9)), ("up", 14), ("down", 5)] {
      turn(state)
      sleep(wait)
      if state == "up" { continue }
      pages("\(state)-overview", 2)
      sleep(30)
      frame("\(state)-overview-later")
    }
    linkStart("late")
    if section("risk") { frame("late-risk-0"); sleep(28); frame("late-risk-1") }
    linkStart("nosettings")
    if section("risk") { sleep(4); pages("nosettings-risk", 2) }
    if section("overview") { frame("nosettings-overview") }
  }

  /// Taps the alarm about the bot and shows where it leads.
  private func tapAlarm(_ name: String) {
    let pill = app.descendants(matching: .any).matching(identifier: "botDown.pill").firstMatch
    guard pill.exists, pill.isHittable else { return say("MISS the alarm on \(name)") }
    pill.tap()
    sleep(3)
    frame("\(name)-tapped")
  }

  /// The labels of the position and its stop beside the whole-screen button, before a zoom, after each and back.
  func testChartZoom() {
    linkStart("zoom")
    guard pad ? section("chart") : go("tab.chart") else { print(app.debugDescription); return }
    sleep(6)
    frame("zoom-0-whole")
    for step in 1...3 {
      if pad { go(word("Zoom In", "Ampliar")) } else { app.pinch(withScale: 1.8, velocity: 2) }
      sleep(2)
      frame("zoom-\(step)-in")
    }
    sleep(15)
    frame("zoom-4-later")
    if pad { _ = section("overview"); _ = section("chart") } else { go("tab.home"); go("tab.chart") }
    sleep(4)
    frame("zoom-5-returned")
    if pad { go(word("Zoom Out", "Reducir")) } else { app.pinch(withScale: 0.5, velocity: -2) }
    sleep(2)
    frame("zoom-6-out")
  }

  /// Risk with a broker balance at the largest and the ordinary text size, and the sheets under its lines.
  func testBrokerMoney() {
    for (name, size) in [("money-largest", "UICTContentSizeCategoryAccessibilityXXXL"), ("money-ordinary", "UICTContentSizeCategoryL")] {
      linkStart(name, size)
      guard go("home.funnel"), go("home.risk") else { print(app.debugDescription); continue }
      pages(name, 9)
      for (sheet, title) in [("balances", word("More balances", "Más saldos")), ("positions", word("Broker positions", "Posiciones en el bróker")),
                             ("fills", word("Fills today", "Ejecuciones hoy"))] {
        let line = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        for _ in 0..<12 where !line.isHittable { app.swipeUp() }
        guard go(title) else { continue }
        pages("\(name)-\(sheet)", 4)
        // Paging back up can have pulled the sheet away already.
        let close = app.buttons["card-sheet.close"].firstMatch
        if close.exists { close.tap() }
        sleep(2)
      }
    }
    print(app.debugDescription)
  }

  /// The iPad's table of the day's trades, upright and sideways.
  func testDayTable() {
    linkStart("table")
    if section("trades") { frame("trades") }
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    frame("trades-sideways")
    XCUIDevice.shared.orientation = .portrait
  }

  func testLinkPad() {
    linkStart("p")
    linkStates("overview", ["unknown"])
    for name in ["risk", "trades"] where section(name) { linkStates(name) }
    section("overview")
    if go("Found") || go("Halladas") || go("FOUND") { linkStates("symbols") } else { print(app.debugDescription) }
    linkStart("q")
    linkFrame("ring-0-runs")
    turn("pause", "commands/entry-stop", "{\"state\":\"on\"}")
    sleep(8)
    linkFrame("ring-1-paused")
    turn("stop", "commands/stop-bot", "{\"mode\":\"leave_open\"}")
    sleep(18)
    linkFrame("ring-2-stopped")
    XCUIDevice.shared.orientation = .landscapeLeft
    linkStart("r")
    linkStates("overview-sideways", ["unknown"])
    XCUIDevice.shared.orientation = .portrait
  }

  /// The narrow cards: Home, Positions and Activity on a phone, upright and sideways; Overview, Symbols and Risk on an iPad.
  func testCards() {
    launch(at: Self.demo)
    sleep(10)
    guard find("tab.home").exists else {
      pages("overview", 3)
      if go("Found") || go("Halladas") || go("FOUND") {
        frame("symbols")
        if go("Fast movers") || go("Movimientos") { frame("symbols-fast") }
      } else { print(app.debugDescription) }
      if section("risk") { pages("risk", 3) }
      return
    }
    pages("home", 3)
    for tab in ["positions", "activity"] where go("tab.\(tab)") { pages(tab, 2) }
    go("tab.home")
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    pages("home-sideways", 4)
    for tab in ["positions", "activity"] where go("tab.\(tab)") { pages("\(tab)-sideways", 2) }
    XCUIDevice.shared.orientation = .portrait
  }

  /// The places still open: an iPhone sideways (the page's end, a swipe from the lowest strip, the
  /// whole-screen chart with each of its sheets, Symbols), or the iPad's Chart and Lab both ways.
  /// Where a finger must land for a sideways page to scroll, on Home and on Symbols.
  func testSideScroll() {
    launch(at: Self.demo)
    sleep(12)
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    let from: [CGFloat] = [0.6, 0.75, 0.85, 0.92, 0.96, 0.985]
    func drags(_ name: String, _ mark: XCUIElement) {
      for across in [0.12, 0.5] as [CGFloat] {
        for low in from {
          let before = mark.frame.minY
          app.coordinate(withNormalizedOffset: CGVector(dx: across, dy: low))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: across, dy: low - 0.45)))
          sleep(1)
          say("\(name) x\(across) y\(low): moved \(mark.frame.minY - before)")
          if low == 0.6 || low == 0.985 { frame("\(name)-\(across)-\(low)") }
          for _ in 0..<2 {
            app.coordinate(withNormalizedOffset: CGVector(dx: across, dy: 0.45))
              .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: across, dy: 0.7)))
          }
          sleep(2)
        }
      }
    }
    drags("home", find("home.funnel"))
    if go("home.funnel"), go("funnel.stage") { drags("symbols", app.staticTexts["FYRE"].firstMatch) }
    XCUIDevice.shared.orientation = .portrait
  }

  func testOpenPlaces() {
    launch(at: Self.demo)
    sleep(10)
    guard find("tab.home").exists else {
      for turned in [false, true] {
        XCUIDevice.shared.orientation = turned ? .landscapeLeft : .portrait
        sleep(4)
        for name in ["chart", "lab", "overview"] where section(name) { pages("\(name)-\(turned ? "side" : "up")", 3) }
      }
      XCUIDevice.shared.orientation = .portrait
      return
    }
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    let funnel = find("home.funnel")
    say("before \(funnel.frame)")
    let low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.985))
    low.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.4)))
    sleep(2)
    say("after low swipe \(funnel.frame)")
    frame("low-swipe")
    for _ in 0..<3 { app.swipeDown() }
    pages("home", 6)
    for tab in ["positions", "activity", "lab"] where go("tab.\(tab)") { pages("\(tab)", 3) }
    if go("tab.home"), go("home.funnel"), go("funnel.stage") {
      frame("symbols")
      app.swipeUp()
      sleep(1)
      frame("symbols-1")
    }
    XCUIDevice.shared.orientation = .portrait
    sleep(3)
    app.terminate()
    app.launch()
    sleep(8)
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    if go("tab.chart") {
      frame("chart")
      print(app.debugDescription)
      for name in ["chart.full.symbol", "Chart options", "Chart settings", "Chart tools", "Time and data", "Indicators"] where go(name) {
        frame("chart-\(name.replacingOccurrences(of: " ", with: "-"))")
        if !go("card-sheet.close") { print(app.debugDescription) }
      }
    }
    XCUIDevice.shared.orientation = .portrait
  }

  /// The six places of the last looks and the devices' places, on a phone or an iPad.
  /// Each of the chart's panels opened, then the phone turned under it, both ways.
  func testTurnPanels() {
    linkStart("turn")
    go("tab.chart")
    for (index, names) in [["Minutes per candle", "Minutos por vela"], ["Chart type", "Tipo de gráfico"],
      ["Chart tools", "Herramientas del gráfico"]].enumerated() {
      for upright in [true, false] {
        XCUIDevice.shared.orientation = upright ? .portrait : .landscapeLeft
        sleep(3)
        let name = "panel\(index)-\(upright ? "up" : "side")"
        let buttons = app.buttons.matching(NSPredicate(format: "label IN %@", names)).allElementsBoundByIndex
        guard let button = buttons.first(where: \.isHittable) else { say("MISS \(name), \(buttons.count)"); continue }
        button.tap()
        sleep(2)
        frame("\(name)-open")
        XCUIDevice.shared.orientation = upright ? .landscapeLeft : .portrait
        sleep(3)
        frame("\(name)-turned")
        say("\(name) panel after the turn: \(app.buttons["card-sheet.close"].exists)")
      }
    }
    XCUIDevice.shared.orientation = .portrait
  }

  /// The Devices page with the places hidden and shown.
  func testDevicesPage() {
    linkStart("devices")
    guard go("home.settings"), go("settings.account"), go("settings.devices") else { return say("MISS devices") }
    sleep(3)
    _ = go("Mac")
    frame("devices-before")
    app.swipeUp()
    sleep(1)
    frame("devices-before-1")
    guard go("devices-show-places") || go(word("Show city and IP", "Mostrar ciudad e IP")) else { return }
    sleep(4)
    frame("devices-after-1")
    app.swipeDown()
    sleep(1)
    frame("devices-after")
  }

  /// Four ways to close a panel while the phone turns, each both ways.
  func testTurnVariants() {
    for variant in ["A", "B", "C"] {
      for upright in [true, false] {
        linkSession = "\(session)-\(variant)\(upright ? 1 : 2)"
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
        launch(at: "http://127.0.0.1:\(Self.wordsPort)/\(linkSession)/open", ["-panelVariant", variant])
        sleep(8)
        _ = go("tab.chart")
        if !upright { XCUIDevice.shared.orientation = .landscapeLeft }
        sleep(3)
        let name = "variant\(variant)-\(upright ? "up" : "side")"
        let buttons = app.buttons.matching(NSPredicate(format: "label IN %@", ["Chart tools", "Herramientas del gráfico"]))
          .allElementsBoundByIndex
        guard let button = buttons.first(where: \.isHittable) else { say("MISS \(name), \(buttons.count)"); continue }
        button.tap()
        sleep(2)
        say("\(name) open: \(app.buttons["card-sheet.close"].exists)")
        XCUIDevice.shared.orientation = upright ? .landscapeLeft : .portrait
        sleep(4)
        frame("\(name)-turned")
        say("\(name) panel after the turn: \(app.buttons["card-sheet.close"].exists)")
        // The panel must open again on the turned screen.
        let again = app.buttons.matching(NSPredicate(format: "label IN %@", ["Chart tools", "Herramientas del gráfico"]))
          .allElementsBoundByIndex.first(where: \.isHittable)
        again?.tap()
        sleep(2)
        frame("\(name)-again")
        say("\(name) open again: \(again != nil) \(app.buttons["card-sheet.close"].exists)")
      }
    }
    XCUIDevice.shared.orientation = .portrait
  }

  /// One symbol page sideways: which drag scrolls it.
  func testSidewaysDrags() {
    linkStart("drags")
    guard go("home.funnel"), go("funnel.stage") else { return say("MISS symbols") }
    sleep(2)
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    let row = { self.app.buttons.matching(NSPredicate(format: "label CONTAINS 'NVRA'")).firstMatch.frame.midY }
    say("window \(app.windows.firstMatch.frame), row \(row())")
    app.swipeUp()
    sleep(2)
    say("app.swipeUp: \(row())")
    app.windows.firstMatch.swipeUp()
    sleep(2)
    say("window.swipeUp: \(row())")
    app.scrollViews.firstMatch.swipeUp()
    sleep(2)
    say("scrollView.swipeUp: \(row()) of \(app.scrollViews.firstMatch.frame)")
    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
      .press(forDuration: 0, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)),
        withVelocity: .default, thenHoldForDuration: 0)
    sleep(2)
    say("drag: \(row())")
    XCUIDevice.shared.orientation = .portrait
  }

  /// The Symbols screen on its side: with its date in the bar, scrolled, and while the link is down.
  func testSidewaysSymbols() {
    linkStart("symbols")
    guard go("home.funnel"), go("funnel.stage") else { return say("MISS symbols") }
    sleep(2)
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(4)
    frame("symbols-side")
    app.swipeUp()
    sleep(1)
    frame("symbols-side-1")
    app.swipeDown()
    turn("down")
    sleep(9)
    frame("symbols-side-down")
    turn("up")
    sleep(14)
    frame("symbols-side-back")
    XCUIDevice.shared.orientation = .portrait
  }

  /// The sweep's own way back to the top of Symbols (the pull request's code), after its six pages down.
  func testSweepSideways() {
    for (name, size) in [("standard", "UICTContentSizeCategoryL"), ("largest", "UICTContentSizeCategoryAccessibilityXXXL")] {
      linkStart("sweep-\(name)", size)
      guard go("home.funnel"), go("funnel.stage") else { say("MISS symbols \(name)"); continue }
      sleep(3)
      for _ in 0..<6 { app.swipeUp(); sleep(1) }
      frame("sweep-\(name)-end")
      let top = sweepReach(app.textFields.firstMatch)
      say("top \(name): \(top)")
      app.swipeDown()
      sleep(3)
      frame("sweep-\(name)-top")
      XCUIDevice.shared.orientation = .landscapeLeft
      sleep(3)
      for page in 0..<4 {
        frame("sweep-\(name)-side-\(page)")
        app.windows.firstMatch.swipeUp()
        sleep(1)
      }
      XCUIDevice.shared.orientation = .portrait
      sleep(3)
    }
  }

  /// Three rules for which change of size closes the sheet: the chart's tools under a turn, and a list of
  /// choices dragged to its full height, which must stay open.
  func testTurnRules() {
    let close = app.buttons["card-sheet.close"].firstMatch
    for variant in ["U", "W", "T"] {
      linkSession = "\(session)-rule\(variant)"
      app.terminate()
      XCUIDevice.shared.orientation = .portrait
      launch(at: "http://127.0.0.1:\(Self.wordsPort)/\(linkSession)/open", ["-panelVariant", variant])
      sleep(8)
      _ = go("tab.lab")
      let list = app.buttons.matching(NSPredicate(format: "label IN %@", ["Compare with", "Comparar con"])).firstMatch
      _ = sweepReach(list)
      if list.exists { list.tap() }
      sleep(2)
      say("\(variant) list open \(close.exists)")
      let top = close.exists ? close.frame.midY : 0
      let window = app.windows.firstMatch
      let from = window.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: window.frame.midX, dy: top))
      from.press(forDuration: 0.1, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)))
      sleep(2)
      frame("rule\(variant)-tall")
      say("\(variant) list after the drag \(close.exists), X \(top) > \(close.exists ? close.frame.midY : 0)")
      if close.exists { close.tap() }
      sleep(2)
      _ = go("tab.chart")
      let tools = app.buttons.matching(NSPredicate(format: "label IN %@", ["Chart tools", "Herramientas del gráfico"])).firstMatch
      say("\(variant) tools \(sweepReach(tools))")
      tools.tap()
      sleep(2)
      say("\(variant) open \(close.exists)")
      XCUIDevice.shared.orientation = .landscapeLeft
      sleep(4)
      say("\(variant) open after the turn \(close.exists)")
      say("\(variant) calls \(app.windows.allElementsBoundByIndex.map(\.identifier))")
      if sweepReach(tools) { tools.tap() }
      sleep(2)
      frame("rule\(variant)-again")
      say("\(variant) open again \(close.exists)")
      if close.exists { close.tap() }
      sleep(2)
      say("\(variant) closed by X \(!close.exists)")
    }
    XCUIDevice.shared.orientation = .portrait
  }

  private func sweepReach(_ element: XCUIElement) -> Bool {
    for turn in 0...6 where !sweepSees(element) {
      let window = app.windows.firstMatch.frame
      let away = element.exists ? element.frame.midY - window.midY : nil
      say("reach \(turn): \(away.map { "\($0)" } ?? "none")")
      let lower = away.map { $0 > 0 } ?? false
      let speed: XCUIGestureVelocity = away.map { abs($0) <= window.height } ?? false ? .slow : .default
      if lower { app.swipeUp(velocity: speed) } else { app.swipeDown(velocity: speed) }
    }
    return sweepSees(element)
  }

  private func sweepSees(_ element: XCUIElement) -> Bool {
    guard element.exists else { return false }
    let frame = element.frame
    guard !frame.isEmpty, app.windows.firstMatch.frame.contains(CGPoint(x: frame.midX, y: frame.midY)), element.isHittable
    else { return false }
    let bar = app.navigationBars.firstMatch
    return !bar.exists || frame.midY > bar.frame.maxY
  }

  /// Home sideways down to its foot, dragged from a card so the tab bar does not hold the drag.
  func testSidewaysHome() {
    for state in ["flat"] {
      linkStart("home-\(state)", start: state)
      XCUIDevice.shared.orientation = .landscapeLeft
      sleep(4)
      for page in 0..<3 {
        frame("home-\(state)-\(page)")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.72))
          .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.2)))
        sleep(2)
      }
      XCUIDevice.shared.orientation = .portrait
      sleep(2)
    }
    XCUIDevice.shared.orientation = .portrait
  }

  /// The day's trades with the sidebar beside them and without, then the Devices page before the check.
  func testTradesTitles() {
    linkStart("trades")
    for turned in [false, true] {
      XCUIDevice.shared.orientation = turned ? .landscapeLeft : .portrait
      sleep(3)
      if section("trades") {
        sleep(3)
        frame("trades-\(turned ? "side" : "up")")
        let show = app.buttons.matching(NSPredicate(format: "label IN %@", ["Show Sidebar", "Mostrar barra lateral"])).firstMatch
        if show.exists, show.isHittable { show.tap(); sleep(3); frame("trades-\(turned ? "side" : "up")-sidebar") }
        app.swipeUp()
        sleep(1)
        frame("trades-\(turned ? "side" : "up")-1")
      }
    }
    XCUIDevice.shared.orientation = .portrait
    linkStart("devices")
    let gear = app.buttons.matching(NSPredicate(format: "identifier == 'sidebar-settings' OR label IN %@",
      ["Settings", "Configuración", "Ajustes"])).firstMatch
    if gear.waitForExistence(timeout: 5) { gear.tap(); sleep(3) }
    go("settings-devices")
    sleep(3)
    app.swipeUp()
    sleep(1)
    frame("devices-tile")
  }

  /// The sidebar closes and opens beside the day's trades, once for each way the titles may follow it.
  func testTitlesSlide0() { titlesSlide(0) }
  func testTitlesSlide1() { titlesSlide(1) }
  func testTitlesSlide3() { titlesSlide(3) }
  func testTitlesSlide4() { titlesSlide(4) }

  private func titlesSlide(_ way: Int) {
    XCUIDevice.shared.orientation = .landscapeLeft
    for way in [way] {
      linkSession = "\(session)-\(way + 1)"
      app.terminate()
      launch(at: "http://127.0.0.1:\(Self.wordsPort)/\(linkSession)/open", ["-titlesTry", "\(way)"])
      sleep(8)
      guard section("trades") else { continue }
      sleep(4)
      frame("way-\(way)")
      for turn in 0..<4 {
        let knob = app.buttons.matching(NSPredicate(format: "label IN %@", ["Hide Sidebar", "Show Sidebar"])).firstMatch
        say("way \(way) turn \(turn) \(Date().timeIntervalSince1970)")
        knob.tap()
        sleep(2)
        if turn == 0 { frame("way-\(way)-closed") }
      }
    }
    XCUIDevice.shared.orientation = .portrait
  }

  func testTables() {
    for page in 0...4 {
      app.terminate()
      XCUIDevice.shared.orientation = .portrait
      launch(at: nil, ["-framesTables", "\(page)"])
      sleep(6)
      frame("tables-\(page)")
      app.swipeUp()
      sleep(1)
      frame("tables-\(page)-1")
    }
  }

  func testLastLooks() {
    linkStart("looks")
    if pad {
      for turned in [false, true] {
        XCUIDevice.shared.orientation = turned ? .landscapeLeft : .portrait
        sleep(4)
        if section("chart") { sleep(4); frame("chart-\(turned ? "side" : "up")") }
      }
      XCUIDevice.shared.orientation = .portrait
      sleep(3)
    } else {
      XCUIDevice.shared.orientation = .landscapeLeft
      sleep(4)
      frame("home-side")
      app.swipeUp()
      sleep(1)
      frame("home-side-1")
      app.swipeDown()
      app.swipeDown()
      if go("tab.chart") {
        sleep(3)
        for name in ["chart.full.symbol", "Chart options", "Chart settings", "Chart tools", "Time and data", "Indicators",
          "Opciones del gráfico", "Ajustes del gráfico", "Herramientas del gráfico"] where go(name) {
          frame("chart-\(name.replacingOccurrences(of: " ", with: "-"))")
          let close = app.buttons["card-sheet.close"].firstMatch
          if close.exists, close.isHittable { close.tap() } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.6)).tap()
          }
          sleep(2)
        }
        frame("chart-after")
        print(app.debugDescription)
      }
      XCUIDevice.shared.orientation = .portrait
      sleep(3)
      if go("tab.home") {
        frame("home-up")
        if go("home.funnel"), go("funnel.stage") {
          frame("symbols-up")
          XCUIDevice.shared.orientation = .landscapeLeft
          sleep(4)
          frame("symbols-side")
          app.swipeUp()
          sleep(1)
          frame("symbols-side-1")
          app.swipeDown()
          let field = app.descendants(matching: .any)
            .matching(NSPredicate(format: "elementType IN %@", [XCUIElement.ElementType.searchField.rawValue,
              XCUIElement.ElementType.textField.rawValue])).firstMatch
          if field.waitForExistence(timeout: 5) {
            field.tap()
            field.typeText("a")
            sleep(2)
            frame("symbols-side-search")
          } else { say("MISS search field") }
          XCUIDevice.shared.orientation = .portrait
          sleep(2)
        }
      }
    }
    linkStart("devices")
    if pad {
      let gear = app.buttons.matching(NSPredicate(format: "identifier == 'sidebar-settings' OR label IN %@",
        ["Settings", "Configuración", "Ajustes"])).firstMatch
      if gear.waitForExistence(timeout: 5) { gear.tap(); sleep(3) } else { say("MISS gear") }
      go("settings-devices")
    } else if go("home.settings"), go("settings.account") {
      go("settings.devices")
    }
    sleep(3)
    go("Mac")
    frame("devices-before")
    app.swipeUp()
    sleep(1)
    frame("devices-before-1")
    if go("devices-show-places") || go(word("Show city and IP", "Mostrar ciudad e IP")) {
      frame("devices-asking")
      sleep(4)
      frame("devices-after-1")
      app.swipeDown()
      sleep(1)
      frame("devices-after")
    } else { print(app.debugDescription) }
    words(4, "open")
    openBot()
    if let pause = button(pauseNames) {
      frame("notice-0")
      pause.tap()
      for step in 1...7 { frame("notice-\(step)"); sleep(1) }
    }
  }
}
