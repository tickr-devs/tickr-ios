import XCTest

/// The bot's commands on Overview in the narrowest window the app allows, on a large display and
/// on small ones: Pause entries and Stop bot on the Safety · bot card, Close all and the position's
/// Close on the Positions card (V4 variant A). Every card is as tall as its content, so every
/// command must lie inside its card and the window, be hittable, and (except pausing, which acts
/// at once and is never pressed here) send nothing on a click, as held action cards. Stop bot held,
/// with open positions, offers its three choices (Close and stop, Leave open, Cancel); Escape
/// withdraws the question, and nothing is sent. Close all held is sent, last.
/// A sent command's outcome stands on its own button while that is in view, and in the command toast
/// only when it is not: "nothing was sent" is checked on both.
/// The commands that left the Safety card (cancel orders, the per-position and
/// all-positions close, the emergency stop) must not come back there.
/// Run in English and in Spanish, whose labels are the longest; the macOS app has one text size
/// (no Dynamic Type on the Mac, Tokens.Typography). The app reads the contract fixtures.
///
/// Small displays (option A: the window fits the screen, so the
/// safety controls are always reachable): the app pretends a 1280 × 800 or a 1024 × 768 display
/// (`screenKey`, LayoutSweep.screenKey); the Mac's own display settings are never changed. The
/// window must fit that display and the whole card must lie inside the window, never right of
/// it (no sideways scroll).
final class OverviewCommandsUITests: XCTestCase {
  /// Environment variable of the fixture API (PreviewAPI.fixturesKey in the app), and the value
  /// that turns it, `smallestKey` and `safetyFirstKey` on.
  static let fixturesKey = "TICKR_FIXTURES"
  static let fixturesOn = "1"
  /// Launch arguments of each language, without restoring windows saved by an earlier run.
  static let english = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES"]
  static let spanish = ["-AppleLanguages", "(es)", "-AppleLocale", "es_US", "-ApplePersistenceIgnoreState", "YES"]
  /// The Overview's sidebar row and screen (AppSection ids), the Safety · bot card
  /// (SafetyCard.id) and the Positions card (PositionsCard.id).
  static let overviewRow = "sidebar-overview"
  static let overviewScreen = "screen-overview"
  static let safetyCard = "overview-safety"
  static let positionsCard = "overview-positions"
  /// Command ids (BotAction.id, PositionDetail.closePrefix) with the fixture's first open position,
  /// ABCD (status-response-v1.json). Pausing acts at once; the others are held.
  static let pause = "pause"
  static let safetyConfirmed = ["stop"]
  /// Buttons of each question that offers more than a yes: Stop bot with the fixture's open
  /// position offers Close and stop, Leave open and Cancel (V4 variant A, StopChoice).
  static let choices = ["stop": 3]
  /// Close all stands in the card's header with two or more open (`CommandDesk.closeAllStands`), so
  /// the fixtures get a second position (`secondPositionKey`).
  static let closeAll = "close-all"
  static let positionsConfirmed = [closeAll, "position-close-ABCD"]
  /// Environment variable that opens a second position (PreviewAPI.secondPositionKey).
  static let secondPositionKey = "TICKR_FIXTURES_SECOND_POSITION"
  /// Ids of the commands the Safety card no longer has (cancel orders, the per-position and
  /// all-positions close, the emergency stop), nor Close all, which stands in the Positions card's header.
  static let notOnSafety = ["cancel", "flatten-ABCD", "flatten-all", "emergency", closeAll]
  /// The narrowest window on the fixtures, in points: TickrMacApp.leastWidth, which this test
  /// target cannot read from the app. With no title text in the title bar, the screens' need is
  /// the wider one in both languages: the sidebar's widest 260 beside Trades & days' least screen
  /// 581 (its table's 525 with the screen's and the card's padding). The title bar's day controls
  /// beside the sidebar need less (about 580).
  static let minWidthEnglish: CGFloat = 841
  static let minWidthSpanish: CGFloat = 841
  /// Environment variable that opens the window at its least size (LayoutSweep.smallestKey).
  static let smallestKey = "TICKR_SMALLEST_WINDOW"
  /// Environment variable that opens Overview with the Safety · bot card at its top
  /// (LayoutSweep.safetyFirstKey): every command is clicked where it stands, never after a
  /// scroll, and away from the screen's bottom edge.
  static let safetyFirstKey = "TICKR_OVERVIEW_SAFETY_FIRST"
  /// The same for the Positions card (LayoutSweep.positionsFirstKey), which wins over
  /// `safetyFirstKey`: on the one-column board the two cards are apart, so its commands are
  /// checked in a second launch with this card at the top.
  static let positionsFirstKey = "TICKR_OVERVIEW_POSITIONS_FIRST"
  /// Environment variable that pretends the display's visible area is at most `<width>x<height>`
  /// points (LayoutSweep.screenKey), and the displays pretended: a 13-inch laptop and a small
  /// display, as `(value, width, height)`.
  static let screenKey = "TICKR_SCREEN"
  static let laptop = (value: "1280x800", width: CGFloat(1280), height: CGFloat(800))
  static let smallDisplay = (value: "1024x768", width: CGFloat(1024), height: CGFloat(768))
  /// The narrowest board (MainNarrow v110, 640 points): one column, the sidebar an icon rail.
  static let narrowest = (value: "640x800", width: CGFloat(640), height: CGFloat(800))
  /// The Live flow card (LiveFlowCard.id): on the one-column board the Bot card comes before it.
  static let liveFlow = "overview-live-flow"
  /// The command toast (CommandToast.id), shown for a sent command whose button is out of view; how
  /// long it is watched for after a click or a withdrawn confirmation, in seconds.
  static let toast = "command-toast"
  static let noToast: TimeInterval = 1
  /// How long Stop bot's card is held, in seconds: its 1.5 s hold (`Tokens.Hold.stopSeconds`) and
  /// a margin.
  static let stopHold: TimeInterval = 2
  /// The same for Close all: its 2 s hold (`Tokens.Hold.closeAllSeconds`) and a margin.
  static let closeAllHold: TimeInterval = 2.5
  /// How long an element may take to appear, and how long a moving element must keep still
  /// before it is read or clicked, polled every `settlePoll`, in seconds.
  static let timeout: TimeInterval = 10
  static let settlePoll: TimeInterval = 0.2
  static let settleQuiet: TimeInterval = 1
  /// Frames a "kept moving" failure names, the latest.
  static let movesShown = 12

  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  func testEveryCommandFitsAndAsksInTheNarrowestWindowInEnglish() {
    check(Self.english, minWidth: Self.minWidthEnglish)
  }

  @MainActor
  func testEveryCommandFitsAndAsksInTheNarrowestWindowInSpanish() {
    check(Self.spanish, minWidth: Self.minWidthSpanish)
  }

  @MainActor
  func testEveryCommandIsReachableOnA1280x800DisplayInEnglish() {
    checkOnDisplay(Self.english, Self.laptop)
  }

  @MainActor
  func testEveryCommandIsReachableOnA1280x800DisplayInSpanish() {
    checkOnDisplay(Self.spanish, Self.laptop)
  }

  @MainActor
  func testEveryCommandIsReachableOnA1024x768DisplayInEnglish() {
    checkOnDisplay(Self.english, Self.smallDisplay)
  }

  @MainActor
  func testEveryCommandIsReachableOnA1024x768DisplayInSpanish() {
    checkOnDisplay(Self.spanish, Self.smallDisplay)
  }

  @MainActor
  func testSafetyComesFirstAndEveryCommandIsReachable640PointsWideInEnglish() {
    checkOnDisplay(Self.english, Self.narrowest, safetyBeforeFlow: true)
  }

  @MainActor
  func testSafetyComesFirstAndEveryCommandIsReachable640PointsWideInSpanish() {
    checkOnDisplay(Self.spanish, Self.narrowest, safetyBeforeFlow: true)
  }

  /// The narrowest window on the pretended display: never larger than it (its least size is
  /// capped to the display, `WindowFit`), at the app's least width or as wide as the display when
  /// that is narrower, and every command reachable inside it. On the one-column board
  /// (`safetyBeforeFlow`) the Positions card is checked in a second launch with it at the top.
  @MainActor
  private func checkOnDisplay(
    _ arguments: [String], _ display: (value: String, width: CGFloat, height: CGFloat), safetyBeforeFlow: Bool = false
  ) {
    let app = launch(arguments, screen: display.value)
    let window = app.windows.firstMatch
    let least = arguments == Self.spanish ? Self.minWidthSpanish : Self.minWidthEnglish
    XCTAssertEqual(window.frame.width, min(least, display.width), accuracy: 1,
      "the window is not at its least width capped to the display")
    XCTAssertLessThanOrEqual(window.frame.height, display.height + 1, "the window is taller than the display")
    openOverview(in: app)
    checkSafety(in: app, window: window)
    if !safetyBeforeFlow { checkPositions(in: app, window: window) }
    if safetyBeforeFlow {
      // One column: the Safety · bot card sits above the Live flow card, first after the header
      // and the day's result.
      let card = app.descendants(matching: .any)[Self.safetyCard].firstMatch
      let flow = app.descendants(matching: .any)[Self.liveFlow].firstMatch
      XCTAssertTrue(flow.waitForExistence(timeout: Self.timeout), "live flow\n\(app.debugDescription)")
      XCTAssertLessThanOrEqual(card.frame.maxY, flow.frame.minY,
        "the Safety card \(card.frame) is not above the flow \(flow.frame)")
      app.terminate()
      let again = launch(arguments, screen: display.value, positionsFirst: true)
      openOverview(in: again)
      checkPositions(in: again, window: again.windows.firstMatch)
    }
  }

  @MainActor
  private func check(_ arguments: [String], minWidth: CGFloat) {
    let app = launch(arguments, screen: nil)
    let window = app.windows.firstMatch
    XCTAssertEqual(window.frame.width, minWidth, accuracy: 1, "the window is not at its least width")
    openOverview(in: app)
    checkSafety(in: app, window: window)
    checkPositions(in: app, window: window)
  }

  /// Launches the app on the fixtures at its least window, Overview showing the Safety · bot card
  /// (or, with `positionsFirst`, the Positions card) at its top, on the display `screen` pretends
  /// (`screenKey`) or the real one.
  ///
  /// An instance still running (a test before left it) is quit first and the launch waits until
  /// it has gone, instead of XCUITest terminating it inside the launch: both stalls seen in CI
  /// ("Lost connection to the application" on #787, "Unable to monitor event loop" on #805) came on
  /// the first window check of a launch that had just terminated an earlier instance.
  @MainActor
  private func launch(_ arguments: [String], screen: String?, positionsFirst: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    if app.state != .notRunning {
      app.terminate()
      XCTAssertTrue(app.wait(for: .notRunning, timeout: Self.timeout), "the earlier instance did not quit")
    }
    app.launchArguments = arguments + TickrUITests.developmentAddress
    app.launchEnvironment[Self.fixturesKey] = Self.fixturesOn
    app.launchEnvironment[Self.secondPositionKey] = Self.fixturesOn
    app.launchEnvironment[Self.smallestKey] = Self.fixturesOn
    app.launchEnvironment[Self.safetyFirstKey] = Self.fixturesOn
    if positionsFirst { app.launchEnvironment[Self.positionsFirstKey] = Self.fixturesOn }
    if let screen { app.launchEnvironment[Self.screenKey] = screen }
    app.launch()
    let window = app.windows.firstMatch
    // The app's state in the message tells a crash at launch (notRunning) from a lost connection.
    XCTAssertTrue(window.waitForExistence(timeout: Self.timeout), "no window after launch, app state \(app.state.rawValue)")
    waitUntilStill(window, "window", in: app)
    return app
  }

  /// Opens Overview from the sidebar.
  @MainActor
  private func openOverview(in app: XCUIApplication) {
    let row = app.descendants(matching: .any)[Self.overviewRow].firstMatch
    XCTAssertTrue(row.waitForExistence(timeout: Self.timeout), "sidebar row\n\(app.debugDescription)")
    row.click()
    let screen = app.descendants(matching: .any)[Self.overviewScreen].firstMatch
    XCTAssertTrue(screen.waitForExistence(timeout: Self.timeout), "overview screen")
  }

  /// The Safety · bot card lies wholly inside the window, holds Pause entries and Stop bot and none
  /// of the commands that left it; Stop bot is held, then asks.
  @MainActor
  private func checkSafety(in app: XCUIApplication, window: XCUIElement) {
    let card = app.descendants(matching: .any)[Self.safetyCard].firstMatch
    waitUntilStill(card, "safety card", in: app)
    assertWithin(card, window, "the Safety card", in: app)
    let pause = card.buttons[Self.pause].firstMatch
    XCTAssertTrue(pause.waitForExistence(timeout: Self.timeout), "pause\n\(app.debugDescription)")
    assertInside(pause, card, Self.pause)
    for id in Self.notOnSafety {
      XCTAssertFalse(card.buttons[id].firstMatch.exists, "\(id) is back on the Safety card")
    }
    checkConfirmed(Self.safetyConfirmed, in: card, app: app, window: window)
  }

  /// Close all and the position's Close on the Positions card: each inside the card and the window,
  /// and neither acts on a click; Close all held to its end is sent, and its outcome stands on the
  /// card alone.
  @MainActor
  private func checkPositions(in app: XCUIApplication, window: XCUIElement) {
    let card = app.descendants(matching: .any)[Self.positionsCard].firstMatch
    waitUntilStill(card, "positions card", in: app)
    checkConfirmed(Self.positionsConfirmed, in: card, app: app, window: window)
    // Last, since the send changes the card. The fixtures answer no command: the button's value
    // says so then, and so does the line under the card's header.
    let closeAll = card.buttons[Self.closeAll].firstMatch
    let rest = said(by: closeAll)
    closeAll.click(forDuration: Self.closeAllHold, thenDragTo: closeAll)
    let deadline = Date.now.addingTimeInterval(Self.timeout)
    // The button says it is busy first, which no line repeats: only the outcome ends the wait.
    while !saysOutcome(card, closeAll, rest), Date.now < deadline {
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "outcome")], timeout: Self.settlePoll)
    }
    XCTAssertTrue(saysOutcome(card, closeAll, rest),
      "\(Self.closeAll) held to its end was not sent, or the card does not say how it ended\n\(app.debugDescription)")
    XCTAssertFalse(app.descendants(matching: .any)[Self.toast].firstMatch.waitForExistence(timeout: Self.noToast),
      "the toast repeats what the card in view says\n\(app.debugDescription)")
  }

  /// Each command lies inside its card and the window and is on. Every one is a held action card
  /// (button library): a click is too short and sends nothing. Stop bot held, with the fixture's
  /// open position, asks what happens to it; Escape withdraws that, and nothing is sent.
  @MainActor
  private func checkConfirmed(_ ids: [String], in card: XCUIElement, app: XCUIApplication, window: XCUIElement) {
    for id in ids {
      let button = card.buttons[id].firstMatch
      XCTAssertTrue(button.waitForExistence(timeout: Self.timeout), "\(id)\n\(app.debugDescription)")
      waitUntilStill(button, id, in: app)
      assertInside(button, card, id)
      XCTAssertTrue(window.frame.contains(button.frame), "\(id) \(button.frame) is not in the window \(window.frame)")
      XCTAssertTrue(button.isEnabled, "\(id) is off")
      let rest = said(by: button)
      button.click()
      assertNotSent(button, rest, "\(id) was sent on a click, without its hold", in: app)
      guard let count = Self.choices[id] else { continue }
      // A mouse hold on the card: the button down for the hold, then up where it went down.
      button.click(forDuration: Self.stopHold, thenDragTo: button)
      let sheet = app.sheets.firstMatch
      XCTAssertTrue(sheet.waitForExistence(timeout: Self.timeout),
        "\(id) held asks what happens to the positions; sent instead: "
          + "\(app.descendants(matching: .any)[Self.toast].firstMatch.exists)\n\(app.debugDescription)")
      // Every choice is there and can be pressed; none is pressed here.
      XCTAssertEqual(sheet.buttons.count, count, "\(id) offers its choices\n\(sheet.debugDescription)")
      for index in 0..<sheet.buttons.count {
        let choice = sheet.buttons.element(boundBy: index)
        XCTAssertTrue(choice.isHittable && choice.isEnabled, "\(id): choice \(choice.label) cannot be pressed")
      }
      // Escape is the question's cancel in every language.
      app.typeKey(.escape, modifierFlags: [])
      XCTAssertTrue(sheet.waitForNonExistence(timeout: Self.timeout), "\(id): the question stays open")
      assertNotSent(button, rest, "\(id) was sent without an answer", in: app)
    }
  }

  /// What VoiceOver reads after the button's title: what the command does, or how the last press ended.
  @MainActor
  private func said(by button: XCUIElement) -> String { button.value as? String ?? "" }

  /// The `button` no longer says `rest`, and a line of the `card` says the same as the button.
  @MainActor
  private func saysOutcome(_ card: XCUIElement, _ button: XCUIElement, _ rest: String) -> Bool {
    let now = said(by: button)
    guard !now.isEmpty, now != rest else { return false }
    return card.staticTexts.matching(NSPredicate(format: "value == %@", now)).firstMatch.exists
  }

  /// No outcome of a command shows within `noToast` seconds: not in the toast, nor on the `button`,
  /// which still says `rest`.
  @MainActor
  private func assertNotSent(_ button: XCUIElement, _ rest: String, _ message: String, in app: XCUIApplication) {
    XCTAssertFalse(rest.isEmpty, "\(button) says nothing\n\(app.debugDescription)")
    XCTAssertFalse(app.descendants(matching: .any)[Self.toast].firstMatch.waitForExistence(timeout: Self.noToast), message)
    XCTAssertEqual(said(by: button), rest, message)
  }

  /// The command lies wholly inside the card, so the card's fixed row cuts none of it off, and a
  /// click on it reaches it.
  @MainActor
  private func assertInside(_ button: XCUIElement, _ card: XCUIElement, _ id: String) {
    XCTAssertTrue(card.frame.contains(button.frame), "\(id) \(button.frame) runs out of the card \(card.frame)")
    XCTAssertTrue(button.isHittable, "\(id) is not hittable")
  }

  /// `element` lies wholly inside `window`. When it does not, the window's and the element's
  /// frames are followed for `timeout` seconds and named in the failure with a picture of the
  /// screen, so a failure says whether either was still moving and where it ended.
  @MainActor
  private func assertWithin(_ element: XCUIElement, _ window: XCUIElement, _ name: String, in app: XCUIApplication) {
    guard !window.frame.contains(element.frame) else { return }
    var trace = ["window \(window.frame) \(name) \(element.frame)"]
    let deadline = Date.now.addingTimeInterval(Self.timeout)
    while Date.now < deadline {
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "follow")], timeout: Self.settlePoll)
      let now = "window \(window.frame) \(name) \(element.frame)"
      if now != trace.last { trace.append(now) }
    }
    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    picture.name = "outside-window"
    picture.lifetime = .keepAlways
    add(picture)
    XCTFail("\(name) is not wholly in the window; frames over \(Self.timeout) s: \(trace.suffix(Self.movesShown))\n"
      + "\(app.debugDescription)")
  }

  /// Waits until `element` exists and has kept the same frame for `settleQuiet` seconds.
  @MainActor
  private func waitUntilStill(_ element: XCUIElement, _ name: String, in app: XCUIApplication) {
    XCTAssertTrue(element.waitForExistence(timeout: Self.timeout), "\(name)\n\(app.debugDescription)")
    let deadline = Date.now.addingTimeInterval(Self.timeout)
    var frame = element.frame
    var stillSince = Date.now
    // The frames it moved through, so a failure says how it moved.
    var moves = [frame]
    while Date.now < deadline {
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "settle")], timeout: Self.settlePoll)
      let now = element.frame
      if now != frame {
        frame = now
        stillSince = .now
        moves.append(now)
      } else if Date.now.timeIntervalSince(stillSince) >= Self.settleQuiet {
        return
      }
    }
    XCTFail("\(name) kept moving through \(moves.suffix(Self.movesShown))\n\(app.debugDescription)")
  }
}
