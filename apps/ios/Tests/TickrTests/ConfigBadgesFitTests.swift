import SwiftUI
import Testing
import TickrDesign
@testable import TickrScreens

/// The configuration card's two badges in a narrow Settings sheet at the largest text size: a line each,
/// so neither is left a part of the width, where its words broke in the middle.
@MainActor
@Suite struct ConfigBadgesFitTests {
  /// The width inside a card of the narrow sheet, in points.
  static let width: CGFloat = 350
  /// What rounding a size to the screen's pixels may add, in points.
  static let rounding: CGFloat = 1
  nonisolated static let languages = ["en", "es-US"]

  private func height(_ view: some View, language: String) -> CGFloat {
    UIHostingController(rootView: view.environment(\.dynamicTypeSize, .accessibility5)
      .environment(\.locale, Locale(identifier: language)))
      .sizeThatFits(in: CGSize(width: Self.width, height: .greatestFiniteMagnitude)).height
  }

  @Test("Each badge has the whole line", arguments: languages)
  func lineEach(language: String) {
    let state = StatusPill(L10n.Settings.configValid, systemImage: Symbols.passed, tone: .profit)
    let same = Badge(L10n.Settings.configSame, tone: .neutral)
    let alone = height(state, language: language) + Tokens.Space.xs + height(same, language: language)
    let both = height(ConfigBadges(valid: true, changedSinceStart: false), language: language)
    #expect(abs(both - alone) <= Self.rounding)
  }
}
