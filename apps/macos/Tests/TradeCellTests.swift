import AppKit
import SwiftUI
import Testing
import TickrDesign
@testable import TickrScreens

/// The cells of a row of the day's trades: their tints under the pointer meet in one band only while
/// every cell is equally tall.
@MainActor
@Suite struct TradeCellTests {
  /// What rounding a size to the screen's pixels may add, in points.
  static let rounding: CGFloat = 0.5
  /// A stock symbol, whose text has a layout priority of its own.
  static let symbol = "MVLD"

  private func height(_ content: some View) -> CGFloat {
    NSHostingView(rootView: TradeCell(lit: true) { content }).fittingSize.height
  }

  @Test("A cell of text is as tall as the row's badge")
  func equalHeights() {
    let badge = height(Badge(L10n.Trades.open, tone: Tone.openPosition))
    let text = height(Text(L10n.Trades.symbol).font(Tokens.Typography.calloutMono))
    let symbol = height(SymbolText(Self.symbol).font(Tokens.Typography.calloutMono))
    #expect(badge > 0)
    #expect(abs(badge - text) <= Self.rounding, "badge \(badge), text \(text)")
    #expect(abs(badge - symbol) <= Self.rounding, "badge \(badge), symbol \(symbol)")
  }
}
