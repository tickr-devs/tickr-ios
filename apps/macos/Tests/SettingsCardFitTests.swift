import AppKit
import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// The title row of a Settings card in a sheet too narrow for its badges: they take a line under the
/// title, never one letter of width beside it.
@MainActor
@Suite struct SettingsCardFitTests {
  /// The width, in points, of a card its title and badges fit in on one line.
  static let roomy: CGFloat = 900
  /// What rounding a size to the screen's pixels may add, in points.
  static let rounding: CGFloat = 1
  nonisolated static let languages = ["en", "es-US"]

  private func badges(valid: Bool = true) -> some View {
    ConfigBadges(valid: valid, changedSinceStart: false)
  }

  private var title: LocalizedStringResource { L10n.Settings.configFile("config/bot.toml") }

  private func card(valid: Bool = true) -> some View {
    SettingsCard(title) { EmptyView() } trailing: { badges(valid: valid) }
  }

  /// The size `view` takes in `width` points, or on its own.
  private func size(_ view: some View, width: CGFloat? = nil, language: String) -> CGSize {
    let shown = view.environment(\.locale, Locale(identifier: language)).frame(width: width)
    let hosted = NSHostingView(rootView: shown)
    hosted.frame = CGRect(origin: .zero, size: hosted.fittingSize)
    hosted.layoutSubtreeIfNeeded()
    return hosted.fittingSize
  }

  @Test("In a narrow sheet the badges add one line under the title", arguments: languages)
  func narrowSheet(language: String) {
    let beside = size(card(), width: Self.roomy, language: language).height
    // Just wide enough for the wider of the two alone, so they do not fit side by side.
    let content = max(size(badges(), language: language).width, size(CardLabel(title), language: language).width)
    let narrow = content + 2 * Tokens.Space.l + Self.rounding
    let under = size(card(), width: narrow, language: language).height
    #expect(under > beside)
    #expect(under <= beside + size(badges(), language: language).height + Tokens.Space.s + Self.rounding)
  }

  @Test("A card just wide enough for the one line keeps the badges whole on it", arguments: languages, [true, false])
  func justFits(language: String, valid: Bool) {
    let beside = size(card(valid: valid), width: Self.roomy, language: language).height
    // The title, the least gap (a spacer between two spacings) and the badges, inside the card's padding.
    let line = size(CardLabel(title), language: language).width + 3 * Tokens.Space.s
      + size(badges(valid: valid), language: language).width
    let height = size(card(valid: valid), width: line + 2 * Tokens.Space.l + Self.rounding, language: language).height
    #expect(abs(height - beside) <= Self.rounding)
  }

  @Test("The two status times keep each its line: one under the other in a sheet too narrow for both",
    arguments: languages)
  func statusTimes(language: String) throws {
    let settings = try fixture(SettingsV1.self, "settings-v1.json")
    let times = StatusTimes(settings: settings)
    let line = size(times, width: Self.roomy, language: language).height
    let both = size(times, language: language).width
    #expect(abs(size(times, width: both + Self.rounding, language: language).height - line) <= Self.rounding)
    let narrow = size(times, width: both - 2 * Self.rounding, language: language).height
    #expect(abs(narrow - (2 * line + Tokens.Space.s)) <= Self.rounding)
  }

  @Test("The recorded days stand three across where every word and the date fit, else in more rows",
    arguments: languages)
  func recordedDays(language: String) throws {
    let days = try fixture(DaysV1.self, "days-v1.json").days
    let day = try #require(days.last)
    let date = DayText.day(day.day)
    let labels = [L10n.Settings.recordedDays, L10n.Settings.firstRecordedDay, L10n.Settings.daysWithBars]
    let words = labels.flatMap { label in
      var label = label
      label.locale = Locale(identifier: language)
      return String(localized: label).split(separator: " ").map(String.init)
    }
    let longest = words.map { size(Text(verbatim: $0).font(Tokens.Typography.body), language: language).width }.max()
    let dateWidth = size(Text(verbatim: date).font(Tokens.Typography.metric), language: language).width
    // The widest thing a tile may not break, inside the tile's padding.
    let least = max(try #require(longest), dateWidth) + 2 * Tokens.Space.m
    let three = 3 * least + 2 * Tokens.Space.s

    let row = size(RecordedDays(days: days), width: Self.roomy, language: language).height
    let tile = size(StatTile(value: date, label: labels[1]), width: Self.roomy, language: language).height
    #expect(abs(row - tile) <= Self.rounding)
    // Wide enough for the three: one row, a label at most on as many lines as it has words.
    let fits = size(RecordedDays(days: days), width: three + 3 * Self.rounding, language: language).height
    #expect(fits < 2 * row + Tokens.Space.s)
    // A little narrower and a tile goes under the others.
    let narrow = size(RecordedDays(days: days), width: three - 3 * Self.rounding, language: language).height
    #expect(narrow >= 2 * row + Tokens.Space.s - Self.rounding)
  }

  @Test("At the accessibility sizes a status time is its words, its figure under them, and nothing over them",
    arguments: languages)
  func statusTimesLargest(language: String) throws {
    func height(_ view: some View) -> CGFloat {
      size(view.environment(\.dynamicTypeSize, .accessibility5), width: Self.roomy, language: language).height
    }
    let settings = try fixture(SettingsV1.self, "settings-v1.json")
    let figure = Format.seconds(settings.statusStaleSeconds.value)
    let tile = height(StatTile(dot: Palette.warning, label: L10n.Settings.staleAfter, value: figure))
    let words = height(Text(L10n.Settings.staleAfter).font(Tokens.Typography.body))
    let under = height(Text(verbatim: figure).font(Tokens.Typography.bodyMono.weight(.bold)))
    #expect(abs(tile - (words + Tokens.Space.xs + under + 2 * Tokens.Space.s)) <= Self.rounding)
    #expect(abs(height(StatusTimes(settings: settings)) - (2 * tile + Tokens.Space.s)) <= Self.rounding)
  }
}
