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
  /// How much the screen's mean brightness (0–1) must move to count as changed.
  static let changed = 0.01
  /// Each appearance switch is measured this many times, each watched this long, in seconds:
  /// the fade (0.4 s) and more.
  static let switches = 3
  static let watchSeconds: TimeInterval = 2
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

  /// Light and Dark, each chosen `switches` times: the app's colours change. For each switch the
  /// log keeps how long after the click the screen began to change and when it stopped changing,
  /// read from pictures of the whole screen (which never wait for the app, unlike an element's
  /// picture), and how far apart those pictures are.
  @MainActor
  func testAppearanceChangesAtOnce() {
    let (app, window) = openSettings()
    var times: [String] = []
    for _ in 0..<Self.switches {
      for choice in ["Dark", "Light"] {
        let target = window.buttons.matching(NSPredicate(format: "label == %@", Self.theme))
          .element(boundBy: Self.choices[choice] ?? 0)
        XCTAssertTrue(target.waitForExistence(timeout: Self.timeout), "no \(choice)\n\(app.debugDescription)")
        let before = Self.brightness()
        let start = Date.now
        target.click()
        var samples: [(TimeInterval, Double)] = []
        while Date.now.timeIntervalSince(start) < Self.watchSeconds {
          samples.append((Date.now.timeIntervalSince(start), Self.brightness()))
        }
        let after = samples.last?.1 ?? before
        let began = samples.first { abs($0.1 - before) > Self.changed }?.0
        let settled = samples.first { abs($0.1 - after) <= Self.changed }?.0
        XCTAssertNotNil(began, "\(choice) never changed the screen")
        let gap = samples.count > 1 ? (samples.last?.0 ?? 0) / Double(samples.count - 1) : 0
        times.append("\(choice) began \(Self.seconds(began)) settled \(Self.seconds(settled))"
          + " (pictures every \(Self.seconds(gap)))")
      }
    }
    // In the run's log too: the result bundle is not kept by every CI run.
    print("appearance-switch-times: \(times.joined(separator: ", "))")
    let note = XCTAttachment(string: times.joined(separator: "\n"))
    note.name = "appearance-switch-times"
    note.lifetime = .keepAlways
    add(note)
  }

  private static func seconds(_ value: TimeInterval?) -> String {
    value.map { "\($0.formatted(.number.precision(.fractionLength(3)))) s" } ?? "never"
  }

  /// The screen's mean brightness, 0 (black) to 1 (white), from its picture scaled to one pixel.
  @MainActor
  private static func brightness() -> Double {
    let image = XCUIScreen.main.screenshot().image
    guard let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return 0 }
    var pixel = [UInt8](repeating: 0, count: Self.pixelBytes)
    let drawn = pixel.withUnsafeMutableBytes { bytes -> Bool in
      guard let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: UInt8.bitWidth,
        bytesPerRow: Self.pixelBytes, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
      context.interpolationQuality = .medium
      context.draw(picture, in: CGRect(x: 0, y: 0, width: 1, height: 1))
      return true
    }
    guard drawn else { return 0 }
    let colours = pixel.prefix(Self.colourBytes)
    return colours.map { Double($0) / Double(UInt8.max) }.reduce(0, +) / Double(colours.count)
  }
}
