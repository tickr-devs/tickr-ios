#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TickrDesign

@Suite @MainActor struct RingFigureTests {
  /// The Mac Overview's ring: its side and line, in points.
  static let room = RingFigureLimit.width(side: 132, line: 10)

  /// `drawn`: what stands in the figure now, as on the way to `text`; nil draws `text` itself.
  private func width(_ text: String, drawn: String? = nil) -> CGFloat {
    let figure = RingFigure(text) { Text(verbatim: drawn ?? text).font($0) }
    return NSHostingController(rootView: figure)
      .sizeThatFits(in: CGSize(width: Self.room, height: .greatestFiniteMagnitude)).width
  }

  @Test("The whole result stays in the ring's opening with clear space, gains and losses to seven digits", arguments: [
    "+$636.15", "−$636.15", "+$1,234.56", "−$1,234.56", "+$14,459.56", "−$14,459.56",
    "+$114,459.56", "−$114,459.56", "+$1,114,459.56", "−$1,114,459.56",
  ])
  func fits(_ amount: String) {
    #expect(width(amount) <= Self.room)
  }

  @Test("An everyday result keeps the ring's own size")
  func everydaySize() {
    let own = NSHostingController(rootView: Text(verbatim: "+$636.15").font(Tokens.Typography.ringFigure))
      .sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)).width
    #expect(width("+$636.15") == own)
  }

  @Test("The size is the end value's alone: a longer or shorter amount still counting there changes nothing",
    arguments: ["+$1,114,448.19", "+$0.00"])
  func sizedByTheEndValue(drawn: String) {
    #expect(width("+$3,536.19", drawn: drawn) == width("+$3,536.19"))
  }
}
#endif
