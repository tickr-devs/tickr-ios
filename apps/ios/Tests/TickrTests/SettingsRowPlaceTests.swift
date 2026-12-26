import SwiftUI
import Testing
@testable import Tickr
@testable import TickrDesign
import TickrKit

/// A row of the Settings menu keeps its height while the bot gives no value for it, so the demo day's
/// switch below stays where the finger is; a row's own chevron stands at its end, never under its words.
@MainActor
@Suite struct SettingsRowPlaceTests {
  /// The width a row has on the narrow and the wide iPhones, in points.
  nonisolated static let widths: [CGFloat] = [300, 340]
  /// What rounding a size to the screen's pixels may add, in points.
  static let rounding: CGFloat = 1
  static let english = Locale(identifier: "en")
  static let spanish = Locale(identifier: "es-US")

  private func height(_ value: Text?, usual: Text?, width: CGFloat, text: DynamicTypeSize, locale: Locale) -> CGFloat {
    let row = SettingsRow(L10n.Settings.advanced, systemImage: SettingsView.advancedSymbol, tone: .neutral) {
      KeptValue(value: value, usual: usual)
    }
    return size(row, width: width, text: text, locale: locale).height
  }

  private func size(_ view: some View, width: CGFloat, text: DynamicTypeSize, locale: Locale) -> CGSize {
    UIHostingController(rootView: view.environment(\.dynamicTypeSize, text).environment(\.locale, locale))
      .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
  }

  /// The width a row's words have beside its chevron.
  private func besideChevron(_ width: CGFloat, text: DynamicTypeSize) -> CGFloat {
    width - Tokens.Space.s - size(Chevron(), width: width, text: text, locale: Self.english).width
  }

  @Test("A missing value keeps its place at every text size", arguments: DynamicTypeSize.allCases, widths)
  func keepsPlace(text: DynamicTypeSize, width: CGFloat) {
    let usual = SettingsView.usualAdvanced
    for locale in [Self.english, Self.spanish] {
      #expect(height(nil, usual: usual, width: width, text: text, locale: locale)
        == height(usual, usual: usual, width: width, text: text, locale: locale))
    }
  }

  @Test("The tour row's chevron adds no line at any text size", arguments: DynamicTypeSize.allCases, widths)
  func tourChevronBeside(text: DynamicTypeSize, width: CGFloat) {
    let words = SettingsRow(TourWords.replay, systemImage: SettingsView.helpSymbol, tone: .highlight) { EmptyView() }
    for locale in [Self.english, Self.spanish] {
      #expect(size(ReplayTourRow(), width: width, text: text, locale: locale).height
        <= size(words, width: besideChevron(width, text: text), text: text, locale: locale).height + Self.rounding)
    }
  }

  @Test("The chevron of a system row that opens something adds no line where values go under the title",
    arguments: DynamicTypeSize.allCases.filter(\.stacksRows), widths)
  func systemChevronBeside(text: DynamicTypeSize, width: CGFloat) {
    func row(opens: Bool) -> some View {
      SystemRow(LiveText.turnOff, symbol: SettingsView.statusSymbol, health: .unknown, note: Text(LiveText.offLine),
        opens: opens) { EmptyView() }
    }
    for locale in [Self.english, Self.spanish] {
      #expect(size(row(opens: true), width: width, text: text, locale: locale).height
        <= size(row(opens: false), width: besideChevron(width, text: text), text: text, locale: locale).height
          + Self.rounding)
    }
  }

  @Test("Each broker key's row is tall enough for a finger", arguments: widths)
  func keyRowsTakeAFinger(width: CGFloat) throws {
    let card = BrokerKeyCard(try fixture(BrokerV1.self, "broker-v1.json"), running: nil)
    #expect(!card.rows.isEmpty)
    // Between two rows stands a divider with a gap on each side.
    let gaps = CGFloat(card.rows.count - 1) * (Tokens.Space.s + Tokens.Space.s)
    #expect(size(BrokerKeyPanel(card), width: width, text: .large, locale: Self.english).height
      >= CGFloat(card.rows.count) * Tokens.Size.touchTarget + gaps)
  }

  @Test("A row that opens in place is tall enough for a finger")
  func expanderTakesAFinger() {
    let row = RowExpander { EmptyView() } label: { Text(L10n.Settings.advanced).font(Tokens.Typography.body) }
    #expect(size(row, width: Self.widths[0], text: .large, locale: Self.english).height >= Tokens.Size.touchTarget)
  }

  @Test("Without the place the row is lower at the largest text size")
  func placeMatters() {
    let usual = SettingsView.usualAdvanced
    #expect(height(nil, usual: nil, width: Self.widths[0], text: .accessibility5, locale: Self.english)
      < height(usual, usual: usual, width: Self.widths[0], text: .accessibility5, locale: Self.english))
  }
}
