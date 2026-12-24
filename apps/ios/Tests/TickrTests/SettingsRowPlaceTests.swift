import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit

/// A row of the Settings menu keeps its height while the bot gives no value for it, so the demo day's
/// switch below stays where the finger is.
@MainActor
@Suite struct SettingsRowPlaceTests {
  /// The width a row has on the narrow and the wide iPhones, in points.
  nonisolated static let widths: [CGFloat] = [300, 340]
  static let english = Locale(identifier: "en")
  static let spanish = Locale(identifier: "es-US")

  private func height(_ value: Text?, usual: Text?, width: CGFloat, text: DynamicTypeSize, locale: Locale) -> CGFloat {
    let row = SettingsRow(L10n.Settings.advanced, systemImage: SettingsView.advancedSymbol, tone: .neutral) {
      KeptValue(value: value, usual: usual)
    }
    return UIHostingController(rootView: row.environment(\.dynamicTypeSize, text).environment(\.locale, locale))
      .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
  }

  @Test("A missing value keeps its place at every text size", arguments: DynamicTypeSize.allCases, widths)
  func keepsPlace(text: DynamicTypeSize, width: CGFloat) {
    let usual = SettingsView.usualAdvanced
    for locale in [Self.english, Self.spanish] {
      #expect(height(nil, usual: usual, width: width, text: text, locale: locale)
        == height(usual, usual: usual, width: width, text: text, locale: locale))
    }
  }

  @Test("Without the place the row is lower at the largest text size")
  func placeMatters() {
    let usual = SettingsView.usualAdvanced
    #expect(height(nil, usual: nil, width: Self.widths[0], text: .accessibility5, locale: Self.english)
      < height(usual, usual: usual, width: Self.widths[0], text: .accessibility5, locale: Self.english))
  }
}
