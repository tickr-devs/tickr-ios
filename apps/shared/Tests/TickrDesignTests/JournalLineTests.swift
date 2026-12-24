import Foundation
import SwiftUI
import Testing
@testable import TickrDesign
@testable import TickrKit

/// A sale's line in the journal: the text, what it made in the result's own colour, then why.
@Suite struct JournalLineTests {
  private func sale(_ result: Decimal?, note: String? = nil) -> AttributedString {
    var event = Board.Event(id: "sale", time: .distantPast, tag: "SOLD", text: "NVRA 44 @ 22.75", tone: .blue,
      sold: "NVRA", note: note)
    event.result = result
    return JournalLine.attributed(event)
  }

  /// The colour of the part of `line` that says `words`; nil when it does not say them.
  private func colour(of words: String, in line: AttributedString) -> Color? {
    line.range(of: words).flatMap { line[$0].swiftUI.foregroundColor }
  }

  @Test("A gain follows the text, signed and in the gain's colour")
  func gain() {
    let amount = Money.unbroken(Money.signedUSD(25))
    let line = sale(25)
    #expect(String(line.characters) == "Sold NVRA 44 @ 22.75 " + amount)
    #expect(colour(of: amount, in: line) == Palette.result(25))
  }

  @Test("A loss is signed and in the loss's colour, not the tag's")
  func loss() {
    let amount = Money.unbroken(Money.signedUSD(-25))
    let line = sale(-25)
    #expect(colour(of: amount, in: line) == Palette.result(-25))
    #expect(Palette.result(-25) != Palette.result(25))
  }

  @Test("Why the shares were sold stands after the result")
  func note() {
    let line = sale(-25, note: "stopped out")
    #expect(String(line.characters).hasSuffix(Money.unbroken(Money.signedUSD(-25)) + " stopped out"))
    #expect(colour(of: "stopped out", in: line) == Palette.textTertiary)
  }

  @Test("A sale without its trade says no result")
  func noResult() {
    #expect(String(sale(nil).characters) == "Sold NVRA 44 @ 22.75")
  }
}
