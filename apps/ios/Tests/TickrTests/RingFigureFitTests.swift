import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

/// The day's result in Home's ring at every text size, with the fonts and the ring side that grow
/// with it: an amount wider than its room loses its minus, and a loss reads as a gain.
@MainActor
@Suite struct RingFigureFitTests {
  /// The room Home's ring gives its figure at `text`: the side as `@ScaledMetric` yields it there.
  private func room(_ text: DynamicTypeSize) -> CGFloat {
    let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(text))
    let side = UIFontMetrics(forTextStyle: .title1).scaledValue(for: Summary.ringSide, compatibleWith: traits)
    return RingFigureLimit.width(side: side, line: Summary.ringLine)
  }

  private func width(_ amount: String, in room: CGFloat, text: DynamicTypeSize) -> CGFloat {
    let figure = RingFigure(amount) { Text(verbatim: amount).font($0) }.environment(\.dynamicTypeSize, text)
    return UIHostingController(rootView: figure)
      .sizeThatFits(in: CGSize(width: room, height: .greatestFiniteMagnitude)).width
  }

  @Test("A result to seven digits stays whole inside the ring", arguments: [
    DynamicTypeSize.large, .xxxLarge, .accessibility5,
  ])
  func fits(text: DynamicTypeSize) throws {
    let room = room(text)
    for digits in ["636.15", "1234.56", "14459.56", "114459.56", "1114459.56"] {
      let value = try #require(Decimal(string: digits))
      for amount in [value, -value] {
        let written = Money.signedUSD(amount)
        #expect(width(written, in: room, text: text) <= room, "\(written)")
      }
    }
  }

  @Test("At the largest text a seven-digit result uses the ring's room instead of dropping to a small font")
  func usesTheRoom() {
    // The text sizes stand about a fifth apart, so the largest that fits takes over three quarters.
    let room = room(.accessibility5)
    #expect(width("−$1,114,459.56", in: room, text: .accessibility5) > 0.75 * room)
  }

  @Test("The room grows with the text")
  func roomGrows() {
    #expect(room(.large) < room(.xxxLarge))
    #expect(room(.xxxLarge) < room(.accessibility5))
  }
}
