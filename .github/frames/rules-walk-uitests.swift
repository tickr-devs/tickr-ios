
// TEMPORARY, never committed (rules-check): the walk of the trading rules.
extension ScreenTourUITests {
  private var walkKind: String { Self.variable("WALK_KIND") ?? "full" }
  private var walkOut: String { Self.variable("WALK_OUT") ?? NSTemporaryDirectory() }

  private func note(_ line: String) {
    let path = walkOut + "/steps.txt"
    let old = (try? String(contentsOfFile: path, encoding: .utf8)) ?? ""
    try? (old + line + "\n").write(toFile: path, atomically: true, encoding: .utf8)
  }
  private func frame(_ name: String) {
    sleep(1)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: walkOut + "/\(name).png"))
  }
  @discardableResult private func step(_ name: String, _ ok: Bool) -> Bool {
    note((ok ? "PASS " : "FAIL ") + name)
    if !ok { frame("FAIL-" + name.replacingOccurrences(of: " ", with: "-")) }
    XCTAssertTrue(ok, name)
    return ok
  }
  private func b(_ id: String) -> XCUIElement { app.buttons["tradingRules." + id].firstMatch }

  /// Scrolls until the element can be tapped, then taps it.
  private func go(_ e: XCUIElement, wait: TimeInterval = 10) -> Bool {
    guard find(e, wait: wait) else { return false }
    e.tap(); sleep(2); return true
  }
  private func find(_ e: XCUIElement, wait: TimeInterval = 10) -> Bool {
    // A lazy list has no row until it is scrolled near.
    _ = e.waitForExistence(timeout: 3)
    for _ in 0..<10 where !e.exists { app.swipeUp(velocity: .slow) }
    guard e.waitForExistence(timeout: wait) else { return false }
    // Over the number pad a swipe scrolls nothing: drag above it.
    for _ in 0..<8 where !e.isHittable && app.keyboards.firstMatch.exists {
      // On the iPad the sheet stands above the middle while the keyboard is up.
      let pad = app.windows.firstMatch.frame.width > 700
      app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: pad ? 0.48 : 0.62)).press(forDuration: 0.05,
        thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: pad ? 0.34 : 0.47)), withVelocity: .slow, thenHoldForDuration: 0.2)
    }
    for i in 0..<16 where !e.isHittable { if i < 8 { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .slow) } }
    // Out from under the bottom edge, where the scroll arrow stands.
    let height = app.windows.firstMatch.frame.height
    for _ in 0..<4 where e.isHittable && e.frame.midY > height * 0.8 {
      let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
      from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)), withVelocity: .slow, thenHoldForDuration: 0.2)
    }
    return e.isHittable
  }
  private func turnShare(_ on: Bool) -> Bool {
    let s = app.switches["tradingRules.useShare"].firstMatch
    guard find(s) else { return false }
    if (s.value as? String == "1") != on {
      s.tap(); sleep(1)
      if (s.value as? String == "1") != on { s.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap(); sleep(1) }
    }
    return (s.value as? String == "1") == on
  }
  private func text(_ id: String) -> String { (app.textFields["tradingRules." + id].firstMatch.value as? String) ?? "none" }
  private func type(_ id: String, _ figure: String) -> Bool {
    let f = app.textFields["tradingRules." + id].firstMatch
    guard go(f) else { return false }
    f.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 10) + figure)
    return true
  }
  /// Brings the card into view, takes its frame, holds it and waits for the sheet to go.
  private func hold(_ id: String, _ shotName: String) -> Bool {
    let card = b(id)
    guard find(card) else { return false }
    note("card says: \(card.label) | \(card.value as? String ?? "") enabled \(card.isEnabled)")
    frame(shotName)
    guard card.isEnabled else { return false }
    card.press(forDuration: 1.5)
    let gone = card.waitForNonExistence(timeout: 25)
    sleep(2)
    return gone
  }
  private func shut() -> Bool {
    let x = app.buttons[Identifier.sheetClose].firstMatch
    guard find(x) else { return false }
    x.tap()
    let gone = x.waitForNonExistence(timeout: 10); sleep(1); return gone
  }
  /// Frames of a screen from the top to the end.
  private func pages(_ name: String, most: Int = 12) {
    var last = Data()
    // The iPad's screens behind the sheet move by themselves: the picture never repeats there.
    let most = app.windows.firstMatch.frame.width > 700 ? min(most, 3) : most
    for i in 0..<most {
      sleep(1)
      let now = XCUIScreen.main.screenshot().pngRepresentation
      if now == last { break }
      try? now.write(to: URL(fileURLWithPath: walkOut + "/\(name)-\(i).png"))
      last = now
      app.swipeUp(velocity: .slow)
    }
  }
  /// Back to the top, and no further: on the iPad a swipe down at the top closes the Settings sheet.
  private func top(_ first: XCUIElement? = nil) {
    let anchor = first ?? b("daily-loss")
    // Under the bar a row still counts as hittable: it must stand below the bar.
    let bar = app.navigationBars.allElementsBoundByIndex.last?.frame.maxY ?? 0
    for _ in 0..<12 where !anchor.isHittable || anchor.frame.minY < bar + 10 { app.swipeDown(velocity: .slow) }
    sleep(1)
  }
  private func row(_ id: String) -> String { let r = b(id); return r.exists ? "\(r.label) | \(r.value as? String ?? "")" : "no row" }
  private var changes: XCUIElementQuery { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "→")) }
}

// TEMPORARY, never committed (rules-check): the hold card in each state, and the figure's layout.
extension ScreenTourUITests {
  private var sheetX: XCUIElement { app.buttons[Identifier.sheetClose].firstMatch }
  private func says(_ card: XCUIElement) -> String { card.exists ? "\(card.label) | \(card.value as? String ?? "") | enabled \(card.isEnabled)" : "no card" }
  private func quick(_ name: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: walkOut + "/\(name).png")) }
  private func flag(_ name: String, _ text: String = "1") { try? text.write(toFile: walkOut + "/" + name, atomically: true, encoding: .utf8) }
  private func waitFile(_ name: String, _ seconds: Int) -> Bool {
    for _ in 0..<seconds { if FileManager.default.fileExists(atPath: walkOut + "/" + name) { return true }; sleep(1) }
    return false
  }
  /// Holds the card (the Mac takes pictures while the file `burst` is there: a press blocks this test),
  /// tries the X and a swipe down while the save is on its way, and waits for the sheet to go.
  private func sendSlowly(_ id: String, _ name: String) {
    let card = b(id), x = sheetX
    guard step("\(name) card in view", find(card)) else { return }
    note("\(name) ready: \(says(card))"); frame(name + "-1-ready")
    guard step("\(name) card can be held", card.isEnabled) else { return }
    let origin = app.coordinate(withNormalizedOffset: .zero)
    let xAt = CGVector(dx: x.frame.midX, dy: x.frame.midY)
    let grab = origin.withOffset(CGVector(dx: app.frame.midX, dy: x.frame.minY - 8))
    flag("burst", name + "-2-held"); sleep(1)
    card.press(forDuration: 1.5)
    try? FileManager.default.removeItem(atPath: walkOut + "/burst")
    quick(name + "-3-sending"); note("\(name) after the hold: \(says(card)), X enabled \(x.exists ? "\(x.isEnabled)" : "gone")")
    step("\(name) X is off while sending", x.exists && !x.isEnabled)
    origin.withOffset(xAt).tap(); quick(name + "-4-x-tapped"); step("\(name) sheet stays after X", card.exists)
    grab.press(forDuration: 0.05, thenDragTo: origin.withOffset(CGVector(dx: app.frame.midX, dy: app.frame.maxY - 40)), withVelocity: .fast, thenHoldForDuration: 0)
    quick(name + "-5-swiped"); step("\(name) sheet stays after the swipe", card.exists)
    var last = ""
    for i in 0..<90 where card.exists {
      quick(String(format: "%@-6-wait-%02d", name, i))
      let now = says(card); if now != last { note("\(name) wait \(i): \(now)"); last = now }
      usleep(200_000)
    }
    step("\(name) sheet closes by itself", card.waitForNonExistence(timeout: 25)); sleep(2)
  }
  /// The open sheet's card while the demo is stopped, and once it is back.
  private func loseLink(_ id: String, _ name: String) {
    let card = b(id)
    guard step("\(name) card in view before the stop", find(card)) else { return }
    flag("stop-demo")
    var off = false
    for _ in 0..<60 where !off { off = card.exists && !card.isEnabled; if !off { sleep(1) } }
    step("\(name) card is off without the bot", off); note("\(name) without the bot: \(says(card))"); frame(name + "-no-link")
    flag("start-demo"); step("\(name) demo is back", waitFile("demo-ready", 200))
    try? FileManager.default.removeItem(atPath: walkOut + "/demo-ready")
    sleep(15); note("\(name) with the bot again: \(says(card))"); frame(name + "-link-again")
  }

  func testCardStates() {
    continueAfterFailure = true
    guard step("open Settings", go(app.buttons[Identifier.settings].firstMatch)),
      step("open Trading rules", go(app.buttons[Rules.row].firstMatch)),
      step("open day loss", go(b("daily-loss"))) else { return }
    if step("unchanged card in view", find(b("set"))) {
      note("unchanged: \(says(b("set")))"); step("unchanged card is off", !b("set").isEnabled); frame("rule-0-unchanged")
    }
    step("one step lower", go(b("less"))); sendSlowly("set", "rule")
    note("row daily-loss: \(row("daily-loss"))")
    let change = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "→")).firstMatch
    if step("open History", go(b("history"))) {
      if step("open the change", go(change)) { sendSlowly("putBack", "back") }
      if step("open a change again", go(change)) { loseLink("putBack", "back"); if sheetX.exists { _ = shut() } }
      step("back to the list", go(app.buttons[Identifier.back].firstMatch))
    }
    top()
    if step("open day loss for the stop", go(b("daily-loss"))), step("lower for the stop", go(b("less"))) { loseLink("set", "rule") }
    note("END")
  }

  /// Where − , the figure and + stand: under the figure at an accessibility text size, else in one row.
  private func placed(_ suffix: String, _ name: String) {
    let less = b("less" + suffix), more = b("more" + suffix), figure = app.textFields["tradingRules.figure" + suffix].firstMatch
    guard step("\(name) + in view", find(more)) else { return }
    let l = less.frame, m = more.frame, f = figure.frame
    note("\(name): figure \(text("figure" + suffix)) \(f), less \(l), more \(m)")
    step("\(name) - and + side by side", abs(l.midY - m.midY) < 2 && l.maxX <= m.minX)
    if walkKind == "largest" { step("\(name) figure on its own line above", f.maxY <= l.minY + 1) }
    else { step("\(name) in one row", abs(f.midY - l.midY) < 4 && l.maxX <= f.minX + 1 && f.maxX <= m.minX + 1) }
    frame(name + "-placed")
    let before = text("figure" + suffix); more.tap(); sleep(1); let once = text("figure" + suffix)
    more.press(forDuration: 2); sleep(1); let held = text("figure" + suffix)
    note("\(name): before \(before), one tap \(once), held 2 s \(held)")
    sleep(1); step("\(name) stops when let go", text("figure" + suffix) == held); frame(name + "-after-hold")
    less.press(forDuration: 2); sleep(1); note("\(name): minus held 2 s \(text("figure" + suffix))")
  }

  func testFigureLayout() {
    continueAfterFailure = true
    guard step("open Settings", go(app.buttons[Identifier.settings].firstMatch)),
      step("open Trading rules", go(app.buttons[Rules.row].firstMatch)),
      step("open day loss", go(b("daily-loss"))) else { return }
    frame("00-sheet"); placed("", "10-amount")
    if step("share on", turnShare(true)) { placed(".share", "20-share") }
    for _ in 0..<8 where !sheetX.isHittable { app.swipeDown(velocity: .slow) }
    pages("30-whole", most: 8)
    let width = app.windows.firstMatch.frame.width
    let wide = app.staticTexts.allElementsBoundByIndex.filter { $0.exists && $0.frame.minX.isFinite && ($0.frame.maxX > width + 1 || $0.frame.minX < -1) }
    step("nothing wider than the screen", wide.isEmpty); for w in wide { note("wide: \(w.label) \(w.frame)") }
    note("END")
  }
}

// TEMPORARY, never committed (rules-check): the Settings menu's row on the iPhone, and the rules page of the wide Settings sheet.
extension ScreenTourUITests {
  /// iPhone: the menu row, the way in and back, its waiting word, the dollars in force and the hours.
  func testRulesRow() {
    continueAfterFailure = true
    let menuRow = app.buttons[Rules.row].firstMatch
    func says() -> String { "\(menuRow.label) | \(menuRow.value as? String ?? "")" }
    func home() -> Bool { top(); return go(app.buttons[Identifier.back].firstMatch) && menuRow.waitForExistence(timeout: 5) }
    guard step("open Settings", go(app.buttons[Identifier.settings].firstMatch)) else { return }
    frame("01-menu"); let status = app.buttons["settings.status"].firstMatch, mode = app.buttons["settings.mode"].firstMatch
    guard step("rules row in the menu", find(menuRow)) else { return }
    step("row stands under Status and control", status.frame.maxY <= menuRow.frame.minY + 2 && menuRow.frame.maxY <= mode.frame.minY + 2)
    let calm = says(); note("row, nothing waits: \(calm)"); step("no waiting word", !calm.contains("waiting"))
    guard step("way in", go(menuRow)) else { return }
    pages("02-rules", most: 4); top()
    for id in ["daily-loss", "trade-loss", "position-size", "premarket", "after-hours"] { note("row \(id): \(row(id))") }
    step("way back", home()); step("way in again", go(menuRow))
    step("open day loss", go(b("daily-loss"))); step("share on", turnShare(true))
    step("type 0.1", type("figure.share", "0.1")); step("typing ends", go(b("typed.share"))); step("hold", hold("set", "03-share-card"))
    for _ in 0..<40 where !row("daily-loss").contains("$4,000") { sleep(2) }
    top(); note("row daily-loss with a share: \(row("daily-loss"))"); step("dollars in force on the page", row("daily-loss").contains("$4,000")); frame("04-in-force")
    step("open day loss again", go(b("daily-loss"))); step("raise the share", go(b("more.share"))); step("hold looser", hold("set", "05-looser-card"))
    top(); note("row daily-loss waits: \(row("daily-loss"))"); step("back to the menu", home())
    note("row, one waits: \(says())"); step("menu says 1 waiting", says().contains("1 waiting")); frame("06-menu-waiting")
    step("in to cancel", go(menuRow)); step("open the waiting rule", go(b("daily-loss"))); step("cancel it", go(b("cancelWaiting"))); sleep(3)
    if b("set").exists { _ = shut() }
    step("back after the cancel", home()); note("row after the cancel: \(says())"); step("waiting word is gone", !says().contains("waiting")); frame("07-menu-after"); note("END")
  }

  private var wideClose: XCUIElement { app.buttons["settings-close"].firstMatch }
  private func mark(_ name: String, _ text: String = "1") { try? text.write(toFile: walkOut + "/" + name, atomically: true, encoding: .utf8) }
  /// Closes the rule's sheet by its X: the Settings sheet under it must stay.
  private func shutRule(_ name: String) {
    step("\(name) closes by its X", shut()); step("\(name) leaves Settings open", wideClose.exists && wideClose.isHittable); frame(name + "-closed")
  }

  /// Wide iPad: the "Trading rules" page of the Settings sheet and the rule sheets over it.
  func testWideRules() {
    continueAfterFailure = true
    XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); frame("00-start")
    let foot = app.buttons["sidebar-settings"].firstMatch
    let gear = foot.waitForExistence(timeout: 10) ? foot : app.navigationBars.buttons.matching(NSPredicate(format: "label IN %@", ["Settings", "Ajustes", "Configuración"])).firstMatch
    guard step("open Settings", go(gear)) else { note("tree: " + String(app.debugDescription.prefix(3000))); return }
    frame("01-settings"); let tab = app.buttons["settings-tab-trading"].firstMatch
    guard step("open the rules page", go(tab)), step("rules are listed", b("daily-loss").waitForExistence(timeout: 15)) else { return }
    sleep(2); pages("02-page", most: 3); for _ in 0..<4 where !b("daily-loss").isHittable { app.swipeDown(velocity: .slow) }
    for id in ["daily-loss", "trade-loss", "position-size", "premarket", "after-hours"] { note("row \(id): \(row(id))") }
    step("open day loss", go(b("daily-loss"))); frame("03-rule-sheet"); note("Settings \(wideClose.frame), rule's X \(app.buttons[Identifier.sheetClose].firstMatch.frame), card \(b("set").frame)")
    shutRule("04-rule")
    step("open day loss to lower", go(b("daily-loss"))); step("one step lower", go(b("less"))); step("stricter hold closes the sheet", hold("set", "05-stricter"))
    step("Settings still open", wideClose.exists); frame("06-after-stricter"); note("row daily-loss: \(row("daily-loss"))")
    step("open day loss to raise", go(b("daily-loss"))); step("two steps up", go(b("more")) && go(b("more")))
    let card = b("set"); mark("face-off"); sleep(3)
    if step("looser card in view", find(card)) {
      note("looser card: \(card.label) | \(card.value as? String ?? "")"); frame("07-looser"); card.press(forDuration: 1.5); sleep(1)
      frame("08-owner-asked"); note("while the owner is asked: \(card.exists ? "\(card.label) | \(card.value as? String ?? "")" : "no card")")
      step("nothing is saved before the answer", card.exists)
      try? FileManager.default.removeItem(atPath: walkOut + "/face-off")
      step("closes after the answer", card.waitForNonExistence(timeout: 30)); sleep(2)
    }
    try? FileManager.default.removeItem(atPath: walkOut + "/face-off")
    step("Settings open after the looser change", wideClose.exists); frame("09-after-looser"); note("row daily-loss waits: \(row("daily-loss"))")
    if step("open History", go(b("history"))) {
      frame("10-history"); for i in 0..<changes.count { note("history \(i): \(changes.element(boundBy: i).label)") }
      if step("open the oldest change", changes.count > 0 && go(changes.element(boundBy: changes.count - 1))) { frame("11-put-back"); shutRule("12-put-back") }
      if step("open it again", changes.count > 0 && go(changes.element(boundBy: changes.count - 1))) { step("put back", hold("putBack", "13-put-back-card")); frame("14-history-after") }
      let title = tab.label
      let back = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@", title, "settings-tab-trading")).firstMatch
      if !step("back capsule to the rules", go(back) && b("daily-loss").waitForExistence(timeout: 5)) { _ = go(app.buttons["settings-tab-status"].firstMatch); _ = go(tab) }
      frame("15-page-after"); note("row daily-loss after the put back: \(row("daily-loss"))")
    }
    step("Settings closes", go(wideClose) && wideClose.waitForNonExistence(timeout: 5)); frame("16-end"); note("END")
  }
}
