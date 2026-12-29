import SwiftUI
import Testing
import TickrDesign
@testable import TickrScreens

/// The head of the open position's card in the iPad Chart's rail at the accessibility text sizes: the
/// result stands under its title, whole, and never wider than the card.
@MainActor
@Suite struct PositionCardHeadLargeTextTests {
  /// What rounding a size to the screen's pixels may add, in points.
  static let rounding: CGFloat = 1
  nonisolated static let sizes = DynamicTypeSize.allCases.filter(\.isAccessibilitySize)
  nonisolated static let languages = ["en", "es-US"]

  private func size(_ view: some View, _ typeSize: DynamicTypeSize, _ language: String) -> CGSize {
    let room = ChartRail.width - Tokens.Space.m * 2
    return UIHostingController(rootView: view.environment(\.dynamicTypeSize, typeSize)
      .environment(\.locale, Locale(identifier: language)))
      .sizeThatFits(in: CGSize(width: room, height: .greatestFiniteMagnitude))
  }

  @Test("The result is whole on its line under the title", arguments: sizes, languages)
  func resultUnderTheTitle(typeSize: DynamicTypeSize, language: String) {
    let head = size(PositionCardHead(r: Decimal(string: "340.8")), typeSize, language)
    let title = size(CardLabel(L10n.Chart.positionOnChart), typeSize, language)
    let line = size(Text(verbatim: "R").font(Tokens.Typography.figure), typeSize, language)
    #expect(head.width <= ChartRail.width - Tokens.Space.m * 2 + Self.rounding)
    #expect(head.height > title.height)
    #expect(head.height <= title.height + Tokens.Space.xs + line.height + Self.rounding)
  }
}
