import AppKit
import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// When an old status was written, with its day, in the narrowest card of the Risk board.
@MainActor
@Suite struct StatusAgeFitTests {
  /// A width the words fit in with room to spare, in points.
  static let roomy: CGFloat = 900
  nonisolated static let languages = ["en", "es-US"]

  private func height(width: CGFloat, today: WireDate, written: Date, language: String) -> CGFloat {
    let text = StatusAgeText(age: .silent(written), today: today).environment(\.locale, Locale(identifier: language))
    let view = NSHostingView(rootView: text.frame(width: width))
    view.layoutSubtreeIfNeeded()
    return view.fittingSize.height
  }

  @Test("The day and the time stand on one line in the narrowest column", arguments: languages)
  func narrowestColumn(language: String) throws {
    let written = try WireDate("2026-12-24").noonInNewYork
    let today = try WireDate("2026-12-26")
    let card = Tokens.Size.gridColumnMin - Tokens.Space.l * CardArrangement.paddedEdges
    let one = height(width: Self.roomy, today: today, written: written, language: language)
    #expect(one > 0)
    #expect(height(width: card, today: today, written: written, language: language) == one)
  }
}
