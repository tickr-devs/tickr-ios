import XCTest

/// Walks every screen of the app against a running bot API (for example `tickr demo`) and
/// keeps a screenshot of each, for comparing the app with the design: every tab (Lab among them),
/// Risk and Settings, Home's funnel sheet and a stage's symbols, the day sheet, Activity's panes,
/// and Home and Chart in landscape with the chart options sheet. It sends no command: the
/// bot-control sheet is opened and cancelled, every other sheet is closed with its own X. Only
/// `testTradingRules` changes settings, and it runs on `tickr demo` alone.
///
/// Run on a booted Simulator (light or dark appearance set with `xcrun simctl ui`):
///   xcodebuild test -project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour" \
///     -destination 'platform=iOS Simulator,name=iPhone 17 Pro' -resultBundlePath tour.xcresult
///   xcrun xcresulttool export attachments --path tour.xcresult --output-path tour
/// Environment: TOUR_API (default http://127.0.0.1:8776, the demo) and TOUR_LANGUAGE (default en).
@MainActor
final class ScreenTourUITests: XCTestCase {
  private static let defaultAPI = "http://127.0.0.1:8776"
  private static let defaultLanguage = "en"
  /// The environment `tickr demo` runs as (config/demo.toml [demo] environment).
  private static let demoEnvironment = "demo"
  /// GET path of the bot status (APIClient.statusPath).
  private static let statusPath = "status"
  /// Seconds the screens get to load and finish their entrance animations.
  private static let settle: UInt32 = 3
  /// Seconds to wait for an element to appear.
  private static let wait: TimeInterval = 10
  /// Seconds a withdrawn question is watched for a command notice, which a send always shows.
  private static let noNotice: TimeInterval = 1
  /// Seconds Stop the bot's card is held: its 1.5 s hold (`Tokens.Hold.stopSeconds`) and a margin.
  private static let stopHold: TimeInterval = 2
  /// Most extra screenshots taken while scrolling one screen down.
  private static let maxScrolls = 4
  /// Accessibility identifiers the tour taps, the same in every language (the app's
  /// `AccessibilityID`).
  private enum Identifier {
    static let botControl = "settings.botControl"
    static let settings = "home.settings"
    /// Settings' rows, in the menu's order (the app's `SettingsView`).
    static let settingsAccount = "settings.account"
    static let settingsStatus = "settings.status"
    static let settingsPages = [
      "settings.mode", "settings.notifications", "settings.history", "settings.advanced", "settings.about",
    ]
    static let risk = "home.risk"
    static let botControlCancel = "botControl.cancel"
    /// Stop bot while positions are open, its two answers, and the command notice.
    static let botControlStop = "botControl.stop"
    static let stopCloseAndStop = "botControl.closeAndStop"
    static let stopLeaveOpen = "botControl.leaveOpen"
    static let notice = "notice"
    /// The tab bar's buttons, in order: the app draws the design's own tab bar.
    static let tabs = ["tab.home", "tab.positions", "tab.chart", "tab.activity", "tab.lab"]
    /// Each pane chip of Activity.
    static let activitySection = "activity.section"
    /// A pushed screen's own back button ("‹ Home").
    static let back = "nav.back"
    /// Home's funnel row and each stage's bar in its "Funnel today" sheet.
    static let funnel = "home.funnel"
    static let funnelStage = "funnel.stage"
    /// Home's day capsule ("Today ▾"), a button only where the day can change.
    static let daySwitch = "home.daySwitch"
    /// The whole-screen chart's symbol, which opens the day's symbols, and its side column's
    /// handle (`FullChartID`).
    static let fullChartSymbol = "chart.full.symbol"
    static let fullChartSide = "chart.full.side"
    /// The X of every card sheet (TickrDesign's `ListCap.closeID`).
    static let sheetClose = "card-sheet.close"
  }
  /// The "Trading rules" screens' identifiers (`SettingsView`, TickrDesign's `TradingRulesView`,
  /// `TradingRuleSheet` and `TradingRulesHistoryView`).
  private enum Rules {
    static let row = "settings.tradingRules"
    static let dailyLoss = "tradingRules.daily-loss"
    static let weeklyLoss = "tradingRules.weekly-loss"
    static let openPositions = "tradingRules.open-positions"
    static let afterHours = "tradingRules.after-hours"
    static let history = "tradingRules.history"
    static let less = "tradingRules.less"
    static let more = "tradingRules.more"
    static let figure = "tradingRules.figure"
    static let typed = "tradingRules.typed"
    static let set = "tradingRules.set"
    static let putBack = "tradingRules.putBack"
  }
  /// Seconds a rule's card is held: its 1 s hold (`Tokens.Hold.ruleSeconds`) and a margin.
  private static let ruleHold: TimeInterval = 1.5
  /// Indices of Home, Chart and Activity in `Identifier.tabs`.
  private static let homeTab = 0
  private static let chartTab = 2
  private static let activityTab = 3

  private var app = XCUIApplication()

  /// One named variable of the test process's environment. Only named reads: the whole
  /// environment is never bound, printed or passed on (CLAUDE.md, hard rule 10).
  private static func variable(_ name: String) -> String? {
    ProcessInfo.processInfo.environment[name]
  }

  override func setUp() async throws {
    continueAfterFailure = true
    // A test that failed in landscape never leaves the next one turned.
    XCUIDevice.shared.orientation = .portrait
    let api = Self.variable("TOUR_API") ?? Self.defaultAPI
    let language = Self.variable("TOUR_LANGUAGE") ?? Self.defaultLanguage
    // No notification question nor first-run tour over the screens (NotificationPermission.asksKey,
    // Tour.showsKey).
    app.launchArguments = ["-apiBaseURL", api, "-AppleLanguages", "(\(language))", "-askForNotifications", "NO",
      "-showTour", "NO"]
    app.launch()
    sleep(Self.settle)
  }

  func testTour() {
    let tabs = Identifier.tabs.map { app.buttons[$0] }
    XCTAssertTrue(tabs[0].waitForExistence(timeout: Self.wait))
    for (index, tab) in tabs.enumerated() {
      tab.tap()
      sleep(Self.settle)
      capture(screen: "tab\(index)")
      if index == Self.homeTab { homeDetails() }
      if index == Self.activityTab { activityDetails() }
    }
    landscape()
  }

  // MARK: - trading rules

  /// Trading rules: a stricter limit works at once, a looser one says when it would start (it is not
  /// sent: nothing here answers the owner's check), and the history offers the way back. It changes
  /// the settings of the bot it runs against, so it is skipped on any bot but `tickr demo`.
  func testTradingRules() async throws {
    let api = Self.variable("TOUR_API") ?? Self.defaultAPI
    guard try await Self.environment(of: api) == Self.demoEnvironment else {
      throw XCTSkip("TOUR_API \(api) is not `tickr demo`: this test changes the bot's settings")
    }
    XCTAssertTrue(tap(app.buttons[Identifier.settings]))
    let row = app.buttons[Rules.row].firstMatch
    guard reveal(row) else { throw XCTSkip("this bot serves no settings") }
    shot("rules-settings-row")
    XCTAssertTrue(tap(row))
    capture(screen: "rules")
    XCTAssertTrue(tap(app.buttons[Rules.dailyLoss]))
    shot("rules-daily-same")
    XCTAssertFalse(app.buttons[Rules.set].firstMatch.isEnabled, "an unchanged value can be set")
    XCTAssertTrue(tap(app.buttons[Rules.more]))
    shot("rules-daily-looser")
    XCTAssertTrue(tap(app.buttons[Rules.less]) && tap(app.buttons[Rules.less]))
    shot("rules-daily-stricter")
    holdSet()
    shot("rules-daily-changed")
    XCTAssertTrue(tap(app.buttons[Rules.dailyLoss]) && tap(app.buttons[Rules.more]) && tap(app.buttons[Rules.more]))
    shot("rules-daily-looser-than-now")
    closeSheet("the rule's sheet")
    XCTAssertTrue(tap(app.buttons[Rules.weeklyLoss]))
    shot("rules-weekly-off")
    XCTAssertTrue(tap(app.switches.firstMatch))
    shot("rules-weekly-on")
    XCTAssertTrue(tap(app.textFields[Rules.figure]))
    shot("rules-weekly-typing")
    XCTAssertTrue(tap(app.buttons[Rules.typed]), "nothing ends typing on the number pad")
    closeSheet("the rule's sheet")
    XCTAssertTrue(tap(app.buttons[Rules.openPositions]))
    shot("rules-positions")
    closeSheet("the rule's sheet")
    for (id, name) in [(Rules.afterHours, "rules-after-hours"), (Rules.history, "rules-history")] {
      XCTAssertTrue(reveal(app.buttons[id]) && tap(app.buttons[id]))
      shot(name)
      if id == Rules.afterHours {
        XCTAssertTrue(tap(app.switches.firstMatch))
        shot("rules-after-hours-switched")
        closeSheet("the rule's sheet")
      }
    }
    // The newest row is the lower daily limit set above.
    XCTAssertTrue(tap(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "→")).firstMatch))
    shot("rules-put-back")
    XCTAssertTrue(app.buttons[Rules.putBack].firstMatch.exists)
  }

  /// The environment the bot at `api` names in its status; nil when it names none.
  private static func environment(of api: String) async throws -> String? {
    guard let url = URL(string: api)?.appending(path: statusPath) else { return nil }
    let (data, _) = try await URLSession.shared.data(from: url)
    let body = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    let status = body?["status"] as? [String: Any]
    return status?["environment"] as? String
  }

  /// Holds the open rule's card until it acts, and waits for its sheet to close.
  private func holdSet() {
    let card = app.buttons[Rules.set].firstMatch
    XCTAssertTrue(card.isEnabled)
    card.press(forDuration: Self.ruleHold)
    XCTAssertTrue(card.waitForNonExistence(timeout: Self.wait), "the rule's sheet stayed open after its hold")
  }

  // MARK: - the way back and the header's touch targets

  /// Apple's least comfortable touch target, in points (HIG).
  private static let touchTarget: CGFloat = 44
  /// The largest accessibility text size the header must still fit.
  private static let accessibilityTextSize = "UICTContentSizeCategoryAccessibilityXXXL"

  /// A pushed screen has the app's own back button, named "Back" for VoiceOver; it goes back, and
  /// so does the swipe from the screen's left edge.
  func testBackButtonAndEdgeSwipe() {
    let settings = app.buttons[Identifier.settings]
    XCTAssertTrue(settings.waitForExistence(timeout: Self.wait))
    settings.tap()
    let back = app.buttons[Identifier.back].firstMatch
    XCTAssertTrue(back.waitForExistence(timeout: Self.wait), "Settings has no back button")
    XCTAssertEqual(back.label, "Back")
    XCTAssertGreaterThanOrEqual(back.frame.height, Self.touchTarget)
    // The edge swipe: from the very left edge, quickly, to past the middle.
    let window = app.windows.firstMatch
    let edge = window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5))
    edge.press(forDuration: 0.01, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)),
      withVelocity: .fast, thenHoldForDuration: 0)
    XCTAssertTrue(back.waitForNonExistence(timeout: Self.wait), "the edge swipe did not go back")
    XCTAssertTrue(settings.waitForExistence(timeout: Self.wait))
    settings.tap()
    XCTAssertTrue(back.waitForExistence(timeout: Self.wait))
    back.tap()
    XCTAssertTrue(back.waitForNonExistence(timeout: Self.wait), "the back button did not go back")
  }

  /// Least height of a navigation bar with its large title whole, in points: the inline bar is 54
  /// tall, the large one 106.
  private static let largeTitleBar: CGFloat = 90

  /// With Thai, a taller script, among the device's languages, the screens pushed from Home
  /// (Settings, Risk, a funnel stage's symbols) still open with their large titles.
  func testLargeTitlesWithTallerScriptAmongLanguages() throws {
    app.terminate()
    let language = try XCTUnwrap(app.launchArguments.firstIndex(of: "-AppleLanguages")) + 1
    app.launchArguments[language] = "(en, th)"
    app.launch()
    sleep(Self.settle)
    XCTAssertTrue(tap(app.buttons[Identifier.settings]), "Home has no Settings")
    checkLargeTitle("Settings")
    for id in [Identifier.risk, Identifier.funnelStage] {
      let row = app.buttons[Identifier.funnel].firstMatch
      XCTAssertTrue(reveal(row) && tap(row), "Home has no funnel row")
      XCTAssertTrue(tap(app.buttons.matching(identifier: id).firstMatch), "the funnel sheet has no \(id)")
      checkLargeTitle(id)
    }
  }

  /// The pushed screen's title is large, not collapsed into the bar; then back to Home.
  private func checkLargeTitle(_ screen: String) {
    XCTAssertGreaterThan(app.navigationBars.firstMatch.frame.height, Self.largeTitleBar, "\(screen) opened collapsed")
    back()
  }

  /// At the largest accessibility text size every header button keeps a 44-point touch target.
  func testHeaderTouchTargetsAtAccessibilitySize() {
    app.terminate()
    app.launchArguments += ["-UIPreferredContentSizeCategoryName", Self.accessibilityTextSize]
    app.launch()
    let settings = app.buttons[Identifier.settings]
    XCTAssertTrue(settings.waitForExistence(timeout: Self.wait))
    for element in [app.buttons[Identifier.daySwitch], settings] {
      XCTAssertGreaterThanOrEqual(element.frame.width, Self.touchTarget)
      XCTAssertGreaterThanOrEqual(element.frame.height, Self.touchTarget)
    }
    shot("a11y-home-header")
    settings.tap()
    let back = app.buttons[Identifier.back].firstMatch
    XCTAssertTrue(back.waitForExistence(timeout: Self.wait))
    XCTAssertGreaterThanOrEqual(back.frame.height, Self.touchTarget)
    shot("a11y-settings-back")
  }

  // MARK: - screens behind Home and Activity

  private func homeDetails() {
    if tap(app.buttons[Identifier.daySwitch]) {
      shot("tab0-day")
      closeSheet("the day sheet")
    }
    funnel()
    funnelRisk()
    if tap(app.buttons[Identifier.settings]) {
      capture(screen: "tab0-settings")
      settingsPage(Identifier.settingsAccount)
      // Pausing entries and stopping the bot live in Settings' "Status and control".
      settingsPage(Identifier.settingsStatus) {
        if tap(app.buttons[Identifier.botControl]) {
          shot("tab0-bot-control")
          if dismiss() { stopChoices() }
        }
      }
      for page in Identifier.settingsPages { settingsPage(page) }
      back()
    }
  }

  /// One screen of Settings: opens it from the menu, captures it, does `work` there and comes back.
  private func settingsPage(_ id: String, _ work: () -> Void = {}) {
    let row = app.buttons[id].firstMatch
    guard reveal(row), tap(row) else {
      XCTFail("Settings has no row \(id)")
      return
    }
    capture(screen: "tab0-" + id.replacingOccurrences(of: ".", with: "-"))
    work()
    back()
  }

  /// With positions open, Stop the bot held asks what happens to them (V4 variant A): Close and
  /// stop and Leave open are both offered, Cancel withdraws, and nothing is sent (no command
  /// notice). The demo day holds positions, so the hold never sends a stop here.
  private func stopChoices() {
    guard tap(app.buttons[Identifier.botControl]) else { return }
    let stop = app.buttons[Identifier.botControlStop].firstMatch
    guard stop.waitForExistence(timeout: Self.wait), stop.isHittable else {
      dismiss()
      return
    }
    stop.press(forDuration: Self.stopHold)
    for id in [Identifier.stopCloseAndStop, Identifier.stopLeaveOpen] {
      let answer = app.buttons[id].firstMatch
      XCTAssertTrue(answer.waitForExistence(timeout: Self.wait), "Stop bot does not offer \(id)")
      XCTAssertTrue(answer.isEnabled, "\(id) is off")
    }
    shot("tab0-stop-choice")
    guard dismiss() else { return }
    XCTAssertFalse(app.descendants(matching: .any)[Identifier.notice].firstMatch.waitForExistence(timeout: Self.noNotice),
      "a command was sent without an answer")
  }

  /// The "Funnel today" sheet, then its first stage's bar (the screeners), which closes the sheet
  /// and pushes that stage's symbols; back to Home from there. The funnel row sits under the
  /// fold, so Home scrolls to it first and back to the top after.
  private func funnel() {
    let row = app.buttons[Identifier.funnel].firstMatch
    defer { for _ in 0..<Self.maxScrolls { app.swipeDown() } }
    guard reveal(row), tap(row) else { return }
    shot("tab0-funnel")
    let stage = app.buttons.matching(identifier: Identifier.funnelStage).firstMatch
    guard tap(stage) else {
      closeSheet("the funnel sheet")
      return
    }
    XCTAssertTrue(app.buttons[Identifier.sheetClose].waitForNonExistence(timeout: Self.wait),
      "the funnel sheet stayed open after a stage was picked")
    capture(screen: "tab0-funnel-stage")
    back()
  }

  /// The Risk screen, from the funnel sheet's Risk row (its way in on iPhone).
  private func funnelRisk() {
    let row = app.buttons[Identifier.funnel].firstMatch
    defer { for _ in 0..<Self.maxScrolls { app.swipeDown() } }
    guard reveal(row), tap(row) else { return }
    guard tap(app.buttons[Identifier.risk].firstMatch) else {
      closeSheet("the funnel sheet")
      return
    }
    capture(screen: "tab0-risk")
    back()
  }

  /// Home in landscape (two columns, the landscape tab bar) and the chart on the whole screen: as it
  /// opens, with its side column the other way, and its symbols; the device is turned back to
  /// portrait after.
  private func landscape() {
    XCUIDevice.shared.orientation = .landscapeLeft
    defer {
      XCUIDevice.shared.orientation = .portrait
      sleep(Self.settle)
    }
    sleep(Self.settle)
    if tap(app.buttons[Identifier.tabs[Self.homeTab]]) {
      capture(screen: "landscape-tab\(Self.homeTab)")
    }
    guard tap(app.buttons[Identifier.tabs[Self.chartTab]]) else { return }
    capture(screen: "landscape-tab\(Self.chartTab)")
    if tap(app.buttons[Identifier.fullChartSide]) {
      shot("landscape-tab\(Self.chartTab)-side")
    }
    if tap(app.buttons[Identifier.fullChartSymbol]) {
      shot("landscape-tab\(Self.chartTab)-symbols")
      closeSheet("the chart's symbols")
    }
  }

  private func activityDetails() {
    let panes = app.buttons.matching(identifier: Identifier.activitySection)
    for index in 0..<panes.count {
      panes.element(boundBy: index).tap()
      sleep(Self.settle)
      capture(screen: "tab3-section\(index)")
    }
  }

  // MARK: - helpers

  private func tap(_ element: XCUIElement) -> Bool {
    guard element.waitForExistence(timeout: Self.wait), element.isHittable else { return false }
    element.tap()
    sleep(Self.settle)
    return true
  }

  /// Closes the bot-control sheet with its own Cancel button, never with a tap elsewhere: the
  /// sheet's other buttons send commands. At the medium height Cancel can sit below the fold, so
  /// the sheet is scrolled (a swipe presses nothing) until Cancel can be tapped. Fails the step,
  /// and leaves the remaining Home screens out, if Cancel cannot be reached or the sheet stays.
  @discardableResult
  private func dismiss() -> Bool {
    let cancel = app.buttons[Identifier.botControlCancel].firstMatch
    guard cancel.waitForExistence(timeout: Self.wait) else {
      XCTFail("the bot-control sheet has no Cancel button")
      return false
    }
    var scrolls = 0
    while !cancel.isHittable && scrolls < Self.maxScrolls {
      app.scrollViews.firstMatch.swipeUp()
      scrolls += 1
    }
    guard cancel.isHittable else {
      XCTFail("Cancel of the bot-control sheet cannot be reached")
      return false
    }
    cancel.tap()
    sleep(Self.settle)
    guard !cancel.exists else {
      XCTFail("the bot-control sheet stayed open after Cancel")
      return false
    }
    return true
  }

  /// Closes the open card sheet with its X (nothing in a card sheet sends a command); fails the
  /// step if the X is missing or the sheet stays.
  private func closeSheet(_ name: String) {
    let close = app.buttons[Identifier.sheetClose].firstMatch
    guard close.waitForExistence(timeout: Self.wait) else {
      XCTFail("\(name) has no close button")
      return
    }
    close.tap()
    XCTAssertTrue(close.waitForNonExistence(timeout: Self.wait), "\(name) stayed open after its X")
    sleep(Self.settle)
  }

  /// Scrolls the screen down until `element` can be tapped; false when it never can.
  private func reveal(_ element: XCUIElement) -> Bool {
    guard element.waitForExistence(timeout: Self.wait) else { return false }
    var scrolls = 0
    while !element.isHittable && scrolls < Self.maxScrolls {
      app.swipeUp()
      scrolls += 1
    }
    return element.isHittable
  }

  /// Back with the screen's own "‹ Home" button (the app hides the system bar).
  private func back() {
    let button = app.buttons[Identifier.back].firstMatch
    XCTAssertTrue(button.waitForExistence(timeout: Self.wait), "the pushed screen has no back button")
    button.tap()
    sleep(Self.settle)
  }

  /// A screenshot of the screen, then more while it scrolls, until the picture stops changing.
  private func capture(screen name: String) {
    var last = shot(name)
    for page in 1...Self.maxScrolls {
      app.swipeUp()
      sleep(1)
      let next = XCUIScreen.main.screenshot().pngRepresentation
      if next == last { break }
      last = shot("\(name)-scroll\(page)")
    }
    for _ in 0..<Self.maxScrolls { app.swipeDown() }
  }

  @discardableResult
  private func shot(_ name: String) -> Data {
    let screenshot = XCUIScreen.main.screenshot()
    let attachment = XCTAttachment(screenshot: screenshot)
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
    return screenshot.pngRepresentation
  }
}
