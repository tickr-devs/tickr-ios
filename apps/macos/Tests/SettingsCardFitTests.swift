import AppKit
import SwiftUI
import Testing
import TickrDesign
@testable import TickrScreens

/// The title row of a Settings card in a sheet too narrow for its badges: they take a line under the
/// title, never one letter of width beside it.
@MainActor
@Suite struct SettingsCardFitTests {
  /// Widths, in points, of a card its title and badges do not fit in on one line, and of one they do.
  static let narrow: CGFloat = 260
  static let roomy: CGFloat = 900
  /// What rounding a size to the screen's pixels may add, in points.
  static let rounding: CGFloat = 1
  nonisolated static let languages = ["en", "es-US"]

  private var badges: some View {
    HStack(spacing: Tokens.Space.xs) {
      StatusPill(L10n.Settings.configValid, tone: .accent)
      Badge(L10n.Settings.configSame, tone: .neutral)
    }
  }

  private var card: some View {
    SettingsCard(L10n.Settings.configFile("config/bot.toml")) { EmptyView() } trailing: { badges }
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
    let beside = size(card, width: Self.roomy, language: language).height
    let under = size(card, width: Self.narrow, language: language).height
    #expect(under > beside)
    #expect(under <= beside + size(badges, language: language).height + Tokens.Space.s + Self.rounding)
  }
}
