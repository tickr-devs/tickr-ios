import AppKit
import SwiftUI
import Testing
import TickrDesign
@testable import TickrScreens

/// The head of the open position's card in the Chart's rail.
@MainActor
@Suite struct PositionCardHeadTests {
  /// What rounding a size to the screen's pixels may add, in points.
  static let rounding: CGFloat = 1
  nonisolated static let languages = ["en", "es-US"]

  @Test("A long result and \"now\" keep their line; the title takes two, a word each", arguments: languages)
  func aLongResultKeepsItsLine(language: String) {
    let locale = Locale(identifier: language)
    var title = L10n.Chart.positionOnChart
    title.locale = locale
    // The same texts with every line break where it belongs.
    let whole = HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      CardLabel(String(localized: title).replacingOccurrences(of: " ", with: "\n"))
      Text(verbatim: "+340.8 R").font(Tokens.Typography.figure)
      Text(L10n.Chart.positionRNow).font(Tokens.Typography.annotation)
    }
    let least = size(whole.fixedSize().environment(\.locale, locale))
    let room = ChartRail.width - Tokens.Space.m * 2
    #expect(least.width <= room)
    let head = PositionCardHead(r: Decimal(string: "340.8")).environment(\.locale, locale)
    #expect(size(head.frame(width: room)).height <= least.height + Self.rounding)
  }

  private func size(_ view: some View) -> CGSize {
    NSHostingView(rootView: view).fittingSize
  }
}
