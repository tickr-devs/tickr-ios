import SwiftUI
import Testing
@testable import TickrDesign

/// The button library's action card and hold policy.
@MainActor
@Suite struct ActionCardTests {
  @Test("A hold card shows HOLD, a tap card TAP")
  func pressTag() {
    let text = Text(ButtonText.tap)
    let held = ActionCard(text, done: text, consequence: text, symbol: Symbols.passed, tone: .accent,
      press: .hold(seconds: Tokens.Hold.startSeconds)) {}
    let tapped = ActionCard(text, done: text, consequence: text, symbol: Symbols.passed, tone: .warning) {}
    #expect(held.content.held)
    #expect(!tapped.content.held)
  }

  @Test("Holds grow with what a command risks: start, then stop and close, then close all and live on")
  func holdOrder() {
    #expect(Tokens.Hold.startSeconds < Tokens.Hold.stopSeconds)
    #expect(Tokens.Hold.stopSeconds == Tokens.Hold.closeSeconds)
    #expect(Tokens.Hold.closeSeconds < Tokens.Hold.closeAllSeconds)
    #expect(Tokens.Hold.closeAllSeconds == Tokens.Hold.liveOnSeconds)
    #expect(Tokens.Hold.rollbackSeconds < Tokens.Hold.startSeconds)
  }

  /// The tile's symbol is a graphic: 3:1 against its fill (WCAG 1.4.11).
  @Test("The tile's ink reads on every action tone's fill in both appearances",
    arguments: PaletteContrastTests.Appearance.allCases)
  func tileContrast(_ appearance: PaletteContrastTests.Appearance) {
    let ink = PaletteContrastTests.RGB(Swatch.onActionTile, appearance)
    for (name, fill) in [("accent", Swatch.accent), ("warning", .warning), ("loss", .loss), ("highlight", .highlight)] {
      let ratio = PaletteContrastTests.ratio(ink, PaletteContrastTests.RGB(fill, appearance))
      #expect(ratio >= Self.graphicMinimum, "\(appearance.rawValue) \(name): \(ratio)")
    }
  }

  /// WCAG non-text contrast.
  static let graphicMinimum = 3.0
}
