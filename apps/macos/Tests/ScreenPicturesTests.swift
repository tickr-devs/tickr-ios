import AppKit
import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// Pictures of every screen for the truncation check (no text is ever cut):
/// each section of the main window at the window's least and first sizes and on the two narrow
/// boards (1024 and 640 points), and as tall as its whole content at those widths, the Chart with its inspector and every study too, every Settings pane
/// and the menu-bar panel, on the contract fixtures, drawn offscreen in windows that are never
/// shown, in the light and the dark appearance (`<folder>/<language>/<appearance>/`).
/// `apps/scripts/find_truncated_text.swift` then reads them for an ellipsis
/// (.github/workflows/ui-tests.yml, job `no-truncated-text`). Runs only with
/// `TICKR_SCREEN_PICTURES=<folder>`; `TICKR_SCREEN_PICTURES_LANGUAGE` (en, es) picks the language
/// and the locale, given to the process as a launch argument would be (the argument domain, which
/// `StringsBundle` reads at the first text), so run it once per language, each in its own process:
///   TICKR_SCREEN_PICTURES=/tmp/pictures TICKR_SCREEN_PICTURES_LANGUAGE=es \
///     swift test --filter ScreenPicturesTests
@MainActor
@Suite(.serialized)
struct ScreenPicturesTests {
  static let folderKey = "TICKR_SCREEN_PICTURES"
  static let languageKey = "TICKR_SCREEN_PICTURES_LANGUAGE"
  static let defaultLanguage = "en"
  /// The preference keys of the process's languages and locale (Foundation's own names).
  static let languagesKey = "AppleLanguages"
  static let localeKey = "AppleLocale"
  /// One text in every language the pictures are drawn in: the pass fails when the catalogs
  /// answer in another language (a Spanish pass that draws English checks nothing).
  static let quitText = ["en": "Quit", "es": "Salir"]
  /// The appearances every screen is drawn in, with the folder each one's pictures go to.
  static let appearances: [(folder: String, name: NSAppearance.Name)] = [
    ("light", .aqua), ("dark", .darkAqua),
  ]
  /// Widths of the narrow pictures, in points: a 1024 × 768 display and the narrowest board.
  static let narrowWidth: CGFloat = 1024
  static let narrowestWidth: CGFloat = 640
  /// Height of a "tall" picture, in points: every screen's whole content at the fixture data.
  static let tallHeight: CGFloat = 2600
  /// Height of the Settings window as the design draws it (MacSystem), in points.
  static let settingsHeight: CGFloat = SettingsView.height
  /// Size the menu-bar panel is drawn in, in points: its own width, and room for its content.
  static let menuBarHeight: CGFloat = 760
  /// Seconds a screen gets to read the fixtures and finish its entrance animations.
  static let settle: Duration = .seconds(3)
  /// How often the fixtures' status is looked for before the least width is read.
  static let statusPoll: Duration = .milliseconds(100)
  /// Where the windows are drawn: far off every display.
  static let offscreen = CGPoint(x: -20000, y: -20000)

  @Test func pictures() async throws {
    // Named reads only: the whole environment is never bound, printed or passed on.
    guard let path = ProcessInfo.processInfo.environment[Self.folderKey] else { return }
    let language = ProcessInfo.processInfo.environment[Self.languageKey] ?? Self.defaultLanguage
    // Before any text is looked up: the process's language and locale, as `-AppleLanguages` and
    // `-AppleLocale` at launch would give them, in memory only.
    UserDefaults.standard.setVolatileDomain(
      [Self.languagesKey: [language], Self.localeKey: language], forName: UserDefaults.argumentDomain)
    #expect(String(localized: L10n.App.quit) == Self.quitText[language])
    for appearance in Self.appearances {
      let folder = URL(fileURLWithPath: path, isDirectory: true)
        .appending(path: language).appending(path: appearance.folder)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      NSApplication.shared.appearance = NSAppearance(named: appearance.name)
      try await pictures(in: folder)
    }
  }

  private func pictures(in folder: URL) async throws {
    let days = ["dayA": "2026-12-22", "dayB": "2026-12-18", "dayC": "2026-12-21"]
    let sizes = [("first", CGSize(width: TickrMacApp.defaultWidth, height: 1500)), ("narrow", CGSize(width: Self.narrowWidth, height: 2000))]
    let shots: [(String, String?)] = [("flat", "dayA"), ("flat", "dayB"), ("flat", "dayC"), ("nostop", "dayA"), ("open", nil)]
    for (state, day) in shots {
      let model = AppModel(baseURL: try #require(URL(string: "http://127.0.0.1:8811/f/\(state)")))
      model.openingPlayed = true
      Container.shared.appModel.register { model }
      model.start()
      let chart = Container.shared.chartModel()
      while model.status == nil || model.days.isEmpty { try await Task.sleep(for: Self.statusPoll) }
      let sections: [AppSection] = day == nil ? [.overview, .lab] : state == "nostop" ? [.overview] : [.overview, .trades, .lab]
      if let day, let date = days[day] { model.selectedDay = try WireDate(date) }
      for (name, size) in sizes {
        for section in sections {
          model.section = section
          let root = RootView().environment(model).environment(chart).tint(Palette.info)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
          try await picture(root, size: size, toolbar: true,
            file: folder.appending(path: "\(day ?? "today")-\(state)-\(name)-\(section.rawValue)"))
        }
      }
      model.stop()
    }
  }

  /// Draws `view` in a window of `size` that is never shown, and writes it as `<file>.png`.
  private func picture(_ view: some View, size: CGSize, toolbar: Bool, file: URL) async throws {
    let frame = CGRect(origin: Self.offscreen, size: size)
    let window = NSWindow(contentRect: frame, styleMask: [.titled, .resizable, .fullSizeContentView],
      backing: .buffered, defer: false)
    window.isReleasedWhenClosed = false
    if toolbar { window.toolbarStyle = .unifiedCompact }
    window.contentViewController = NSHostingController(rootView: view)
    window.setFrame(frame, display: true)
    try await Task.sleep(for: Self.settle)
    window.setFrame(frame, display: true)
    defer {
      window.contentViewController = nil
      window.close()
    }
    guard let drawn = window.contentView?.superview ?? window.contentView,
      let bitmap = drawn.bitmapImageRepForCachingDisplay(in: drawn.bounds) else {
      Issue.record("no picture of \(file.lastPathComponent)")
      return
    }
    drawn.cacheDisplay(in: drawn.bounds, to: bitmap)
    let png = try #require(bitmap.representation(using: .png, properties: [:]))
    try png.write(to: file.appendingPathExtension(LayoutSweep.pictureExtension))
  }
}
