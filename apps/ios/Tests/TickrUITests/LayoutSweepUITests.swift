import XCTest

/// Layout sweep: every tab, Risk, Settings, Symbols (upright and in landscape), Home's funnel and day sheets and Activity's panes,
/// scrolled to their end, then Home and Chart in landscape with the panel of the day's symbols, then a turn
/// with the chart's tools open (they must close), in English and Spanish at the default and at large Dynamic
/// Type sizes, for checking that nothing slides under the bars, overlaps or gets clipped. CI reads every picture for truncated text
/// (apps/scripts/find_truncated_text.swift). Run on each iPhone size (CI: .github/workflows/layout-sweep.yml runs it
/// on an iPhone SE, a standard and a Pro Max against `tickr demo`):
///   xcodebuild test -project apps/ios/Tickr.xcodeproj -scheme "Tickr iOS Screen Tour" \
///     -destination 'platform=iOS Simulator,name=iPhone 17' \
///     -only-testing:TickrUITests/LayoutSweepUITests -resultBundlePath sweep.xcresult
///   xcrun xcresulttool export attachments --path sweep.xcresult --output-path sweep
/// Skipped unless SWEEP_API is set (the demo's API, http://127.0.0.1:8776). SWEEP_LANGUAGE keeps the
/// sweep to one language ("en" or "es"), SWEEP_TEXT to the "standard" or the "largest" text sizes.
/// Sends no command.
@MainActor
final class LayoutSweepUITests: XCTestCase {
  /// Languages of the sweep: English, and Spanish, whose texts are the longest.
  private static let languages = ["en", "es"]
  /// Dynamic Type sizes (UIContentSizeCategory raw values), by their name in SWEEP_TEXT: the default
  /// and the largest standard one, then the largest accessibility size, where text is likeliest to
  /// be cut.
  private static let textSizes: KeyValuePairs = [
    "standard": ["UICTContentSizeCategoryL", "UICTContentSizeCategoryXXXL"],
    "largest": ["UICTContentSizeCategoryAccessibilityXXXL"],
  ]
  /// Seconds a tab gets to load and finish its entrance animations.
  private static let settle: UInt32 = 3
  /// Seconds to wait for the tab bar, then for the first answer of the demo.
  private static let wait: TimeInterval = 15
  /// Accessibility identifiers of the tab bar's buttons, in order (the app's `AccessibilityID`):
  /// the app draws the design's own tab bar, so the tabs are found by identifier.
  private static let tabs = ["tab.home", "tab.positions", "tab.chart", "tab.activity", "tab.lab"]
  /// Screens pushed from Home (Risk, from the funnel sheet's Risk row; Settings; Symbols, from the
  /// sheet's first stage), the way back from them, and Activity's panes.
  private static let homeScreens = ["home.risk", "home.settings", symbols]
  /// A stage of the funnel sheet, which opens the day's symbols.
  private static let symbols = "funnel.stage"
  /// Settings, and the rows of its menu, each opening a screen of its own.
  private static let settings = "home.settings"
  private static let settingsPages = [
    "settings.account", "settings.status", "settings.mode", "settings.notifications", "settings.history",
    "settings.advanced", "settings.about",
  ]
  /// The sheet each pushed screen opens from, when it is not on Home itself.
  private static let screenSheets = ["home.risk": funnel, symbols: funnel]
  private static let back = "nav.back"
  private static let activitySection = "activity.section"
  /// Activity's panes on today: the trades, what was not taken and the events.
  private static let activityPanes = 3
  /// Home's sheets: the funnel row and the day capsule (a button only where the day can change),
  /// in the order the sweep opens them; and the X that closes every card sheet
  /// (TickrDesign's `ListCap.closeID`).
  private static let homeSheets = [funnel, daySwitch]
  /// The funnel row, on Home once the status is read.
  private static let funnel = "home.funnel"
  private static let daySwitch = "home.daySwitch"
  private static let sheetClose = "card-sheet.close"
  /// A drag that scrolls an open panel, from and to, in points from the corner of its X: it starts inside the
  /// panel also where that is a popover, which a touch beside it closes.
  private static let panelDrag = (from: CGVector(dx: -40, dy: 220), to: CGVector(dx: -40, dy: 60))
  /// The variable that has the system's log messages repeated in an app's output.
  private static let outputMirror = "OS_ACTIVITY_DT_MODE"
  /// The whole-screen chart's symbol, which opens the day's symbols (`FullChartID`).
  private static let chartSymbol = "chart.full.symbol"
  /// The name of the chart's tools button, in the sweep's languages.
  private static let chartTools = ["Chart tools", "Herramientas del gráfico"]
  /// Indices of Home, Chart and Activity in `tabs`.
  private static let homeTab = 0
  private static let chartTab = 2
  private static let activityTab = 3
  /// Where a tab is tapped, as shares of its size: its middle, right above its lower edge.
  private static let lowEdge = CGVector(dx: 0.5, dy: 0.95)
  /// Most extra pictures taken while scrolling one tab down.
  private static let maxScrolls = 6
  /// Cells across and down a picture is reduced to before two are compared.
  private static let gridWidth = 64
  private static let gridHeight = 128
  /// How far a cell's grey level (0 to 255) must differ to count as changed, and the share of changed
  /// cells that means the screen scrolled: ticking prices and clocks change a few cells only.
  private static let cellChange = 12
  private static let scrolledShare = 0.02

  override func setUp() async throws {
    continueAfterFailure = true
    XCUIDevice.shared.orientation = .portrait
    guard ProcessInfo.processInfo.environment["SWEEP_API"] != nil else {
      throw XCTSkip("SWEEP_API is not set: the layout sweep needs `tickr demo`")
    }
  }

  func testSweep() {
    let api = ProcessInfo.processInfo.environment["SWEEP_API"] ?? ""
    let only = ProcessInfo.processInfo.environment["SWEEP_LANGUAGE"]
    let text = ProcessInfo.processInfo.environment["SWEEP_TEXT"]
    let sizes = Self.textSizes.filter { text == nil || text == $0.key }.flatMap(\.value)
    XCTAssertFalse(sizes.isEmpty, "SWEEP_TEXT names no text sizes: \(text ?? "")")
    let languages = Self.languages.filter { only == nil || only == $0 }
    XCTAssertFalse(languages.isEmpty, "SWEEP_LANGUAGE names no language: \(only ?? "")")
    for language in languages {
      for size in sizes {
        let app = XCUIApplication()
        app.launchArguments = [
          "-apiBaseURL", api, "-AppleLanguages", "(\(language))", "-UIPreferredContentSizeCategoryName", size,
          // No notification question over the screens (NotificationPermission.asksKey).
          "-askForNotifications", "NO",
          // No first-run tour over the screens (Tour.showsKey).
          "-showTour", "NO",
        ]
        // System messages stay out of the app's output: xcodebuild reads it slower than the sweep's
        // queries fill it on a busy runner, and the app then stands still until a query times out.
        app.launchEnvironment[Self.outputMirror] = "NO"
        // Ends the app of the size before, too: no step of its own, which can fail once every picture is taken.
        app.launch()
        let tabs = Self.tabs.map { app.buttons[$0] }
        guard tabs[0].waitForExistence(timeout: Self.wait) else {
          XCTFail("no tab bar (\(language), \(size))")
          continue
        }
        // The first pictures are of the read day, not of the screens waiting for the bot's first answer.
        guard app.buttons[Self.funnel].firstMatch.waitForExistence(timeout: Self.wait) else {
          XCTFail("Home got no status from the demo (\(language), \(size))")
          continue
        }
        sleep(Self.settle)
        let prefix = "\(language)-\(size.replacingOccurrences(of: "UICTContentSizeCategory", with: ""))"
        for (index, tab) in tabs.enumerated() {
          tapLowEdge(tab, prefix)
          sleep(Self.settle)
          capture(app, "\(prefix)-tab\(index)")
          if index == Self.homeTab { home(app, prefix) }
          if index == Self.activityTab { activity(app, prefix) }
        }
        landscape(app, prefix)
        // At an accessibility size the sheet opened upright stays open through the turn.
        if Self.textSizes.contains(where: { $0.key == "standard" && $0.value.contains(size) }) {
          turnUnderPanel(app, prefix)
        }
      }
    }
  }

  /// The funnel and day sheets, each scrolled through and closed; then Risk, Settings and Symbols,
  /// each scrolled through, then back to Home.
  private func home(_ app: XCUIApplication, _ prefix: String) {
    for (index, id) in Self.homeSheets.enumerated() {
      let button = app.buttons[id].firstMatch
      // The day switch stands in the bar itself.
      guard reach(button, in: app, clearOfBar: id != Self.daySwitch) else {
        // There is no day switch where the day cannot change.
        if button.exists || id != Self.daySwitch { XCTFail("\(id) cannot be tapped (\(prefix))") }
        continue
      }
      button.tap()
      sleep(Self.settle)
      capture(app, "\(prefix)-tab0-sheet\(index)")
      closeSheet(app, id)
    }
    for (index, id) in Self.homeScreens.enumerated() {
      if let sheet = Self.screenSheets[id] {
        let opener = app.buttons[sheet].firstMatch
        guard reach(opener, in: app, clearOfBar: true) else {
          XCTFail("\(sheet) cannot be tapped (\(prefix))")
          continue
        }
        opener.tap()
        sleep(Self.settle)
      }
      let button = app.buttons[id].firstMatch
      // A sheet opens at its top, and at the largest text its row is further down.
      let inSheet = Self.screenSheets[id] != nil
      guard reach(button, in: app, below: inSheet) else {
        XCTFail("\(id) cannot be tapped (\(prefix))")
        // An open sheet would cover every screen after it.
        if let sheet = Self.screenSheets[id] { closeSheet(app, sheet) }
        continue
      }
      button.tap()
      sleep(Self.settle)
      capture(app, "\(prefix)-tab0-screen\(index)")
      if id == Self.settings { settingsPages(app, "\(prefix)-tab0-screen\(index)") }
      if id == Self.symbols { sideways(app, "\(prefix)-tab0-screen\(index)-landscape") }
      // The screen's own back button scrolls with it: back to the top first.
      let back = app.buttons[Self.back].firstMatch
      if reach(back, in: app) { back.tap() } else { XCTFail("no way back from \(id) (\(prefix))") }
      sleep(Self.settle)
    }
  }

  /// Symbols, which is open, from its top in landscape; then back to portrait. The way back stands in the
  /// bar at any scroll, so the page's top is told by its search field; one more pull shows what is above it.
  private func sideways(_ app: XCUIApplication, _ name: String) {
    let top = reach(app.textFields.firstMatch, in: app, clearOfBar: true)
    XCTAssertTrue(top, "no top to go back to (\(name))")
    app.swipeDown()
    sleep(Self.settle)
    XCUIDevice.shared.orientation = .landscapeLeft
    sleep(Self.settle)
    capture(app, name)
    XCUIDevice.shared.orientation = .portrait
    sleep(Self.settle)
  }

  /// Each screen of Settings' menu, scrolled through, then back to the menu. From the last row up:
  /// the menu is at its end after its own pictures, so the last row is the nearest.
  private func settingsPages(_ app: XCUIApplication, _ prefix: String) {
    for (index, id) in Self.settingsPages.enumerated().reversed() {
      let row = app.buttons[id].firstMatch
      guard reach(row, in: app, clearOfBar: true) else {
        XCTFail("\(id) cannot be tapped (\(prefix))")
        continue
      }
      row.tap()
      sleep(Self.settle)
      capture(app, "\(prefix)-page\(index)")
      let back = app.buttons[Self.back].firstMatch
      if reach(back, in: app) { back.tap() } else { XCTFail("no way back from \(id) (\(prefix))") }
      sleep(Self.settle)
    }
  }

  /// Home and the whole-screen Chart in landscape, each scrolled through, and the chart's symbols;
  /// then back to portrait.
  private func landscape(_ app: XCUIApplication, _ prefix: String) {
    XCUIDevice.shared.orientation = .landscapeLeft
    defer {
      XCUIDevice.shared.orientation = .portrait
      sleep(Self.settle)
    }
    sleep(Self.settle)
    for index in [Self.homeTab, Self.chartTab] {
      let tab = app.buttons[Self.tabs[index]]
      guard tab.waitForExistence(timeout: Self.wait) else {
        XCTFail("no tab bar in landscape (\(prefix))")
        return
      }
      // The whole-screen chart hides the tab bar: its symbol says that the tap opened it.
      tapLowEdge(tab, prefix, opens: index == Self.chartTab ? app.buttons[Self.chartSymbol].firstMatch : nil)
      sleep(Self.settle)
      capture(app, "\(prefix)-landscape-tab\(index)")
    }
    let symbol = app.buttons[Self.chartSymbol].firstMatch
    guard reach(symbol, in: app) else {
      XCTFail("Chart has no symbol button in landscape (\(prefix))")
      return
    }
    symbol.tap()
    sleep(Self.settle)
    capture(app, "\(prefix)-landscape-tab\(Self.chartTab)-symbols", panel: app.buttons[Self.sheetClose].firstMatch)
    closeSheet(app, Self.chartSymbol)
  }

  /// The chart's tools opened upright, then the phone turned under them: the open panel closes, and it
  /// opens again at its button on the turned screen. Then back to portrait.
  private func turnUnderPanel(_ app: XCUIApplication, _ prefix: String) {
    defer {
      XCUIDevice.shared.orientation = .portrait
      sleep(Self.settle)
    }
    tapLowEdge(app.buttons[Self.tabs[Self.chartTab]], prefix)
    let tools = app.buttons.matching(NSPredicate(format: "label IN %@", Self.chartTools)).firstMatch
    let close = app.buttons[Self.sheetClose].firstMatch
    guard reach(tools, in: app, clearOfBar: true) else {
      XCTFail("Chart has no tools button (\(prefix))")
      return
    }
    tools.tap()
    XCTAssertTrue(close.waitForExistence(timeout: Self.wait), "the chart's tools did not open (\(prefix))")
    XCUIDevice.shared.orientation = .landscapeLeft
    guard close.waitForNonExistence(timeout: Self.wait) else {
      XCTFail("the chart's tools stayed open while the phone turned (\(prefix))")
      _ = shot("\(prefix)-turned-tools")
      return
    }
    sleep(Self.settle)
    guard reach(tools, in: app) else {
      XCTFail("Chart has no tools button in landscape (\(prefix))")
      return
    }
    tools.tap()
    XCTAssertTrue(close.waitForExistence(timeout: Self.wait), "the tools did not open again (\(prefix))")
    sleep(Self.settle)
    _ = shot("\(prefix)-turned-tools")
    closeSheet(app, Self.chartTools[0])
  }

  /// Taps a tab in its lowest part, which lies in the home indicator's strip: the whole height of the
  /// bar takes touches there too. Fails if the tap does not choose the tab, or does not bring
  /// `screen` where the tab opens one without the bar.
  private func tapLowEdge(_ tab: XCUIElement, _ prefix: String, opens screen: XCUIElement? = nil) {
    let name = tab.identifier
    tab.coordinate(withNormalizedOffset: Self.lowEdge).tap()
    let opened = if let screen {
      screen.waitForExistence(timeout: Self.wait)
    } else {
      tab.wait(for: \.isSelected, toEqual: true, timeout: Self.wait)
    }
    XCTAssertTrue(opened, "\(name) took no touch at its lower edge (\(prefix))")
  }

  /// Closes the open card sheet with its X; fails if the X is missing or the sheet stays (the
  /// next pictures would show the sheet, not the screen).
  private func closeSheet(_ app: XCUIApplication, _ opener: String) {
    let close = app.buttons[Self.sheetClose].firstMatch
    guard close.waitForExistence(timeout: Self.wait), close.isHittable else {
      XCTFail("the sheet of \(opener) has no close button")
      return
    }
    close.tap()
    XCTAssertTrue(close.waitForNonExistence(timeout: Self.wait), "the sheet of \(opener) stayed open")
    sleep(Self.settle)
  }

  /// Scrolls until `element` is on the screen; false when it never is. One the screen has not built
  /// yet is looked for further up, or further down for one `below`. A row of the content itself must
  /// also be `clearOfBar`.
  private func reach(
    _ element: XCUIElement, in app: XCUIApplication, below: Bool = false, clearOfBar: Bool = false
  ) -> Bool {
    for _ in 0...Self.maxScrolls where !onScreen(element, in: app, clearOfBar: clearOfBar) {
      // An element that has a place is scrolled to from whichever side it is on: slowly near the screen,
      // so that it is not passed, and at full speed from further away, or a long page is never climbed.
      let window = app.windows.firstMatch.frame
      let away = element.exists ? element.frame.midY - window.midY : nil
      let lower = away.map { $0 > 0 } ?? below
      let speed: XCUIGestureVelocity = away.map { abs($0) <= window.height } ?? false ? .slow : .default
      if lower { app.swipeUp(velocity: speed) } else { app.swipeDown(velocity: speed) }
    }
    return onScreen(element, in: app, clearOfBar: clearOfBar)
  }

  /// Whether `element` can be tapped inside the window: a scrolled-away one has no point to tap, and
  /// one that stopped under the status bar is in the window but gets no touch. A row that stands under
  /// the navigation bar counts as hittable, but a tap there scrolls the page to its top and opens
  /// nothing: with `clearOfBar` it has to be below the bar.
  private func onScreen(_ element: XCUIElement, in app: XCUIApplication, clearOfBar: Bool) -> Bool {
    guard element.exists else { return false }
    let frame = element.frame
    let inWindow = !frame.isEmpty && app.windows.firstMatch.frame.contains(CGPoint(x: frame.midX, y: frame.midY))
    guard inWindow, element.isHittable else { return false }
    guard clearOfBar else { return true }
    let bar = app.navigationBars.firstMatch
    return !bar.exists || frame.midY > bar.frame.maxY
  }

  /// Each of Activity's panes, scrolled through. A pane is found by its words: one scrolled off the
  /// screen can leave the tree, and the places of the others then shift. The page is at its end after
  /// its own pictures, so it first goes back up until every pane is there.
  private func activity(_ app: XCUIApplication, _ prefix: String) {
    let panes = app.buttons.matching(identifier: Self.activitySection)
    for _ in 0...Self.maxScrolls where panes.count < Self.activityPanes { app.swipeDown() }
    XCTAssertEqual(panes.count, Self.activityPanes, "Activity does not show all its panes (\(prefix))")
    for (index, words) in panes.allElementsBoundByIndex.map(\.label).enumerated() {
      let pane = panes.matching(NSPredicate(format: "label == %@", words)).firstMatch
      guard reach(pane, in: app, clearOfBar: true) else {
        XCTFail("Activity's pane \(index) cannot be tapped (\(prefix))")
        continue
      }
      pane.tap()
      XCTAssertTrue(
        pane.wait(for: \.isSelected, toEqual: true, timeout: Self.wait),
        "Activity's pane \(index) did not open (\(prefix))")
      sleep(Self.settle)
      capture(app, "\(prefix)-tab3-section\(index)")
    }
  }

  /// A picture of the screen, then more while it scrolls, until a swipe moves nothing any more.
  /// `close` is the X of an open panel: the panel is scrolled then, not the screen.
  private func capture(_ app: XCUIApplication, _ name: String, panel close: XCUIElement? = nil) {
    var last = shot(name)
    for page in 1...Self.maxScrolls {
      if let close {
        let header = close.coordinate(withNormalizedOffset: .zero)
        header.withOffset(Self.panelDrag.from).press(forDuration: 0, thenDragTo: header.withOffset(Self.panelDrag.to))
      } else {
        // The window's swipe: the app's own scrolls nothing in landscape on an iPhone without a Home button.
        app.windows.firstMatch.swipeUp()
      }
      sleep(1)
      let next = grid(XCUIScreen.main.screenshot())
      let changed = zip(last, next).count { abs(Int($0) - Int($1)) > Self.cellChange }
      if Double(changed) < Self.scrolledShare * Double(next.count) { break }
      last = shot("\(name)-scroll\(page)")
    }
  }

  private func shot(_ name: String) -> [UInt8] {
    let screenshot = XCUIScreen.main.screenshot()
    let attachment = XCTAttachment(screenshot: screenshot)
    attachment.name = name
    attachment.lifetime = .keepAlways
    add(attachment)
    return grid(screenshot)
  }

  /// The picture in grey, reduced to `gridWidth` by `gridHeight` cells.
  private func grid(_ screenshot: XCUIScreenshot) -> [UInt8] {
    let size = CGSize(width: Self.gridWidth, height: Self.gridHeight)
    var cells = [UInt8](repeating: 0, count: Self.gridWidth * Self.gridHeight)
    guard let image = screenshot.image.cgImage else {
      XCTFail("a picture of the screen cannot be read")
      return cells
    }
    cells.withUnsafeMutableBytes { bytes in
      let context = CGContext(
        data: bytes.baseAddress, width: Self.gridWidth, height: Self.gridHeight, bitsPerComponent: 8,
        bytesPerRow: Self.gridWidth, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
      context?.interpolationQuality = .medium
      context?.draw(image, in: CGRect(origin: .zero, size: size))
    }
    return cells
  }
}
