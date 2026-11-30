import AppKit
import XCTest

/// The Settings window (⌘,) on the fixture API: every tab keeps the window's one size (the
/// design's compact width), and choosing Light or Dark changes the window's colours. Each tab's
/// picture and how long each appearance switch took to show are kept as the run's attachments.
final class SettingsWindowUITests: XCTestCase {
  /// Environment variable of the fixture API (PreviewAPI.fixturesKey in the app) and its value.
  static let fixturesKey = "TICKR_FIXTURES"
  static let fixturesOn = "1"
  /// English, no restored windows, no first-run tour, a development address that needs no
  /// sign-in, and the app started in the light appearance.
  static let arguments = [
    "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ApplePersistenceIgnoreState", "YES",
    "-showTour", "NO", "-apiBaseURL", "http://127.0.0.1:8766", "-appearance", "light",
  ]
  /// The Settings tab buttons (SettingsTab.buttonID).
  static let tabs = ["general", "trading", "notifications", "environment", "storage", "advanced"]
  static let tabPrefix = "settings-tab-"
  /// The window's width in points (SettingsView.width), which this test target cannot read.
  static let width: CGFloat = 680
  /// The Appearance switch's segments, which share its label (settings.theme), and the places of
  /// Light and Dark among them (System, Light, Dark: ThemeCard.choices).
  static let theme = "Theme"
  static let choices = ["Light": 1, "Dark": 2]
  /// How long an element may take to appear, in seconds.
  static let timeout: TimeInterval = 10
  /// How long a tab is given to draw before its picture, in seconds.
  static let drawSeconds: TimeInterval = 1
  /// How far the screen's thumbnail must move at its most (mean difference of its colours, 0–1) to
  /// count as changed at all: a tab switch moves it about 0.003, an appearance switch about 0.45.
  static let changed = 0.001
  /// Share of a switch's largest difference at which it counts as begun, and the share left at
  /// which it counts as settled: relative, so a small and a large change are timed alike.
  static let begunShare = 0.5
  static let settledShare = 0.1
  /// Side of the screen's thumbnail, in pixels.
  static let thumbSide = 16
  /// Each switch is measured this many times, each watched this long, in seconds: well past the
  /// moment the screen settles.
  static let switches = 3
  static let watchSeconds: TimeInterval = 2
  /// Tabs clicked for the comparison: a plain change of what the window shows, through the same
  /// clicks and pictures, so its time is what the test harness itself takes.
  static let comparisonTabs = ["notifications", "general"]
  /// One RGBA pixel: four bytes, the first three its colour.
  static let pixelBytes = 4
  static let colourBytes = 3

  override func setUpWithError() throws {
    continueAfterFailure = false
  }

  @MainActor
  private func openSettings() -> (XCUIApplication, XCUIElement) {
    let app = XCUIApplication()
    app.launchArguments = Self.arguments
    app.launchEnvironment[Self.fixturesKey] = Self.fixturesOn
    app.launch()
    XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: Self.timeout), "no window after launch")
    app.typeKey(",", modifierFlags: .command)
    let general = app.descendants(matching: .any)[Self.tabPrefix + Self.tabs[0]].firstMatch
    XCTAssertTrue(general.waitForExistence(timeout: Self.timeout), "no Settings\n\(app.debugDescription)")
    let window = app.windows.containing(.any, identifier: Self.tabPrefix + Self.tabs[0]).firstMatch
    return (app, window)
  }

  /// Every tab: the same window size, the design's width, and a picture of it.
  @MainActor
  func testEveryTabKeepsTheWindowsOneSize() {
    let (app, window) = openSettings()
    var sizes: [String: CGSize] = [:]
    for tab in Self.tabs {
      app.descendants(matching: .any)[Self.tabPrefix + tab].firstMatch.click()
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "draw")], timeout: Self.drawSeconds)
      sizes[tab] = window.frame.size
      let picture = XCTAttachment(screenshot: window.screenshot())
      picture.name = "settings-\(tab)"
      picture.lifetime = .keepAlways
      add(picture)
    }
    let first = sizes[Self.tabs[0]]
    for (tab, size) in sizes {
      XCTAssertEqual(size, first, "\(tab) resized the window: \(sizes)")
    }
    XCTAssertEqual(first?.width ?? 0, Self.width, accuracy: 1, "window width \(String(describing: first))")
  }

  /// The tabs whose panes may be taller than the window, how far a scroll moves them (points of
  /// the wheel), and the label of the chevron a pane with more below it shows (kit.scroll.more).
  static let longTabs = ["general", "trading", "notifications", "environment", "storage", "advanced"]
  static let scrollDelta: CGFloat = -600
  static let moreBelow = "Scroll down"
  /// Most wheel scrolls tried on one pane before giving up on its end.
  static let maxScrolls = 20
  /// How far, in points, the pane's last words may sit past its frame and still count as shown
  /// (the bottom padding and the edge fade).
  static let edgeSlack: CGFloat = 4
  /// A trackpad swipe: how many change events, how many pixels each, and the time between events
  /// in seconds (a trackpad reports at about 60 Hz).
  static let swipeSteps = 30
  static let swipeStep: Int32 = 20
  static let swipeInterval: TimeInterval = 0.016

  /// Every pane with more below it (its chevron shows) scrolls to its end with a mouse wheel:
  /// the wheel over the pane moves its content until its last words are in view and the chevron
  /// is gone. The log keeps, for each tab, whether it had more below, how far it moved and where
  /// its last words are.
  @MainActor
  func testLongPanesScroll() {
    checkLongPanesScroll(by: "wheel") { point, _ in point.scroll(byDeltaX: 0, deltaY: Self.scrollDelta) }
  }

  /// The same with a trackpad's two-finger swipe: continuous pixel events with a begin, changes
  /// and an end, as a trackpad sends them (a wheel's events carry no phase).
  @MainActor
  func testLongPanesScrollWithTrackpad() {
    checkLongPanesScroll(by: "trackpad") { _, location in Self.swipe(at: location, phased: true, to: Self.appPID()) }
  }

  /// The same pixel events without a phase: a control for the trackpad test, so a failure there
  /// says whether the phases or the posted events themselves are what the pane ignores.
  @MainActor
  func testLongPanesScrollWithPixelEvents() {
    checkLongPanesScroll(by: "pixels") { _, location in Self.swipe(at: location, phased: false, to: Self.appPID()) }
  }

  @MainActor
  private func checkLongPanesScroll(by device: String, scroll: (XCUICoordinate, CGPoint) -> Void) {
    let (app, window) = openSettings()
    var stuck: [String] = []
    var notes: [String] = []
    for tab in Self.longTabs {
      app.descendants(matching: .any)[Self.tabPrefix + tab].firstMatch.click()
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "draw")], timeout: Self.drawSeconds)
      let more = window.buttons[Self.moreBelow].firstMatch.exists
      // The pointer rests over the pane first: a card it lights is in both pictures.
      let point = window.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
      point.hover()
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "hover")], timeout: Self.drawSeconds)
      // Down until the picture stops moving, then the pane's last words must be in view: a pane
      // that stops short of its end fails.
      var moves = 0
      var total = 0.0
      for _ in 0..<Self.maxScrolls {
        let before = Self.thumbnail(of: window)
        scroll(point, point.screenPoint)
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "scroll")], timeout: Self.drawSeconds)
        let moved = Self.difference(Self.thumbnail(of: window), before)
        if moved <= Self.changed { break }
        moves += 1
        total += moved
      }
      let picture = XCTAttachment(screenshot: window.screenshot())
      picture.name = "scrolled-\(device)-\(tab)"
      picture.lifetime = .keepAlways
      add(picture)
      let pane = window.scrollViews.firstMatch
      let last = pane.staticTexts.allElementsBoundByIndex.last
      let shown = last.map { pane.frame.insetBy(dx: 0, dy: -Self.edgeSlack).contains($0.frame) } ?? false
      let lastText = last.map { "\($0.frame)" } ?? "none"
      let moreAfter = window.buttons[Self.moreBelow].firstMatch.exists
      notes.append("\(tab): more below \(more), moves \(moves), moved \(total), more after \(moreAfter), "
        + "pane \(pane.frame), last text \(lastText) shown \(shown)")
      if more && (moves == 0 || !shown || moreAfter) { stuck.append(tab) }
    }
    print("settings-scroll-\(device): \(notes.joined(separator: "; "))")
    XCTAssertEqual(stuck, [], "these panes did not scroll to their end by \(device): \(notes)")
  }

  /// The app under test: the frontmost app while its Settings window is open.
  @MainActor
  private static func appPID() -> pid_t {
    NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 0
  }

  /// One two-finger swipe up the trackpad at `location` (screen points, top left origin): a
  /// began event, `swipeSteps` changes of `swipeStep` pixels each, and an ended event; without
  /// `phased`, only the changes, with no phase.
  @MainActor
  private static func swipe(at location: CGPoint, phased: Bool, to pid: pid_t) {
    func post(_ pixels: Int32, phase: CGScrollPhase?) {
      guard let event = CGEvent(scrollWheelEvent2Source: nil, units: .pixel, wheelCount: 1, wheel1: pixels,
        wheel2: 0, wheel3: 0) else { return }
      event.location = location
      event.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
      if let phase { event.setIntegerValueField(.scrollWheelEventScrollPhase, value: Int64(phase.rawValue)) }
      // Straight to the app: a test runner may not post into the system's event stream.
      event.postToPid(pid)
      _ = XCTWaiter.wait(for: [XCTestExpectation(description: "swipe")], timeout: Self.swipeInterval)
    }
    if phased { post(0, phase: .began) }
    for _ in 0..<Self.swipeSteps { post(-Self.swipeStep, phase: phased ? .changed : nil) }
    if phased { post(0, phase: .ended) }
  }

  /// Light and Dark, each chosen `switches` times, and for comparison a tab switch as often: for
  /// each switch the log keeps how long after the click the screen began to change and when it
  /// stopped changing, read from pictures of the whole screen (which never wait for the app,
  /// unlike an element's picture), and how far apart those pictures are.
  @MainActor
  func testAppearanceChangesAtOnce() {
    let (app, window) = openSettings()
    var times: [String] = []
    var unchanged: [String] = []
    for _ in 0..<Self.switches {
      for choice in ["Dark", "Light"] {
        let target = window.buttons.matching(NSPredicate(format: "label == %@", Self.theme))
          .element(boundBy: Self.choices[choice] ?? 0)
        XCTAssertTrue(target.waitForExistence(timeout: Self.timeout), "no \(choice)\n\(app.debugDescription)")
        let line = Self.watch(target)
        if line.began == nil { unchanged.append(choice) }
        times.append("\(choice) \(line.text)")
      }
      for tab in Self.comparisonTabs {
        let target = app.descendants(matching: .any)[Self.tabPrefix + tab].firstMatch
        times.append("tab \(tab) \(Self.watch(target).text)")
      }
    }
    // In the run's log too: the result bundle is not kept by every CI run.
    print("appearance-switch-times: \(times.joined(separator: ", "))")
    let note = XCTAttachment(string: times.joined(separator: "\n"))
    note.name = "appearance-switch-times"
    note.lifetime = .keepAlways
    add(note)
    XCTAssertEqual(unchanged, [], "these switches never changed the screen: \(times)")
  }

  /// Clicks `target` and watches the screen for `watchSeconds`.
  @MainActor
  private static func watch(_ target: XCUIElement) -> (began: TimeInterval?, text: String) {
    let before = thumbnail()
    let start = Date.now
    target.click()
    var samples: [(TimeInterval, [Double])] = []
    while Date.now.timeIntervalSince(start) < watchSeconds {
      samples.append((Date.now.timeIntervalSince(start), thumbnail()))
    }
    let after = samples.last?.1 ?? before
    let peak = samples.map { difference($0.1, before) }.max() ?? 0
    let moved = peak > changed
    let began = moved ? samples.first { difference($0.1, before) > peak * begunShare }?.0 : nil
    let settled = moved ? samples.first { difference($0.1, after) <= peak * settledShare }?.0 : nil
    let gap = samples.count > 1 ? (samples.last?.0 ?? 0) / Double(samples.count - 1) : 0
    let text = "began \(seconds(began)) settled \(seconds(settled)) (pictures every \(seconds(gap)),"
      + " largest difference \(peak.formatted(.number.precision(.fractionLength(3)))))"
    return (began, text)
  }

  /// Mean difference of two thumbnails' colours, 0 (same) to 1.
  private static func difference(_ one: [Double], _ other: [Double]) -> Double {
    guard one.count == other.count, !one.isEmpty else { return 1 }
    return zip(one, other).map { abs($0 - $1) }.reduce(0, +) / Double(one.count)
  }

  private static func seconds(_ value: TimeInterval?) -> String {
    value.map { "\($0.formatted(.number.precision(.fractionLength(3)))) s" } ?? "never"
  }

  /// The element's picture scaled to `thumbSide` × `thumbSide`, as `thumbnail()`.
  @MainActor
  private static func thumbnail(of element: XCUIElement) -> [Double] {
    pixels(element.screenshot().image)
  }

  /// The screen's picture scaled to `thumbSide` × `thumbSide`: its colours, 0–1, three a pixel.
  @MainActor
  private static func thumbnail() -> [Double] {
    pixels(XCUIScreen.main.screenshot().image)
  }

  private static func pixels(_ image: NSImage) -> [Double] {
    guard let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return [] }
    var pixels = [UInt8](repeating: 0, count: thumbSide * thumbSide * pixelBytes)
    let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
      guard let context = CGContext(data: bytes.baseAddress, width: thumbSide, height: thumbSide,
        bitsPerComponent: UInt8.bitWidth, bytesPerRow: thumbSide * pixelBytes, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
      context.interpolationQuality = .medium
      context.draw(picture, in: CGRect(x: 0, y: 0, width: thumbSide, height: thumbSide))
      return true
    }
    guard drawn else { return [] }
    return pixels.enumerated().filter { $0.offset % pixelBytes < colourBytes }.map { Double($0.element) / Double(UInt8.max) }
  }
}
