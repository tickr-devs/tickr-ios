import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

/// Home's amounts at the largest text size inside a card of the narrowest iPhone: an amount wider
/// than its room is cut at the screen's edge, or breaks before its cents.
@MainActor
@Suite struct LargestAmountsFitTests {
  /// The narrowest iPhone's width less the page's and the card's insets on both sides.
  private static let room: CGFloat = 375 - 4 * Tokens.Space.l
  private static let amounts: [Decimal] = [636, 69_600, 1_234_567, -1_234_567]

  private func size(_ view: some View, text: DynamicTypeSize, width: CGFloat = room) -> CGSize {
    UIHostingController(rootView: view.environment(\.dynamicTypeSize, text))
      .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
  }

  @Test("A position's result stays inside its card", arguments: [DynamicTypeSize.large, .accessibility5])
  func positionResult(text: DynamicTypeSize) {
    for amount in Self.amounts {
      let tag = SizedToFit { DeltaTag(amount, text: Money.signedUSD(amount)) }
      #expect(size(tag, text: text).width <= Self.room, "\(Money.signedUSD(amount))")
    }
  }

  @Test("At the reader's own size where it fits")
  func ownSize() {
    let tag = DeltaTag(636, text: Money.signedUSD(636))
    #expect(size(SizedToFit { tag }, text: .large) == size(tag, text: .large))
  }

  @Test("A legend line breaks after its word, never inside the amount", arguments: [
    DynamicTypeSize.large, .accessibility2, .accessibility5,
  ])
  func legendLine(text: DynamicTypeSize) {
    for amount in Self.amounts {
      let line = SizedToFit { WholeWords("Closed \(Money.unbroken(Money.signedUSD(amount)))").font(.subheadline.monospaced()) }
      let whole = size(line, text: text)
      // At most two lines: the word, then the amount; three lines at the size drawn would be a cut amount.
      let oneLine = size(Text(verbatim: "Closed").font(.subheadline.monospaced()), text: text).height
      #expect(whole.width <= Self.room, "\(Money.signedUSD(amount))")
      #expect(whole.height < 2.5 * oneLine, "\(Money.signedUSD(amount))")
    }
  }
}
