import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

/// The three figures of a position's protection while it has no stop to count R from.
@MainActor
@Suite struct ProtectionFiguresTests {
  /// The narrowest iPhone's width less the page's and the card's insets on both sides.
  private static let room: CGFloat = 375 - 4 * Tokens.Space.l

  /// 4,000 shares bought at 10 that fell to 9.50 and rose to 37.68, with `stop`.
  private func marks(stop: Decimal?) throws -> PositionMarks {
    let json = """
      {"start": "2026-11-16T15:00:00.000Z", "open": "10", "high": "37.68", "low": "9.50", "close": "30",
       "volume": "100"}
      """
    let bar = try Wire.decoder().decode(BarV1.self, from: Data(json.utf8))
    return try #require(PositionMarks(bars: [bar], entry: 10, stop: stop, quantity: 4_000, openedAt: bar.start.date))
  }

  @Test("In R while there is a stop, else in the whole position's dollars, never those of one share")
  func excursion() throws {
    #expect(ProtectionFigures.excursion(try marks(stop: 9)) == "−0.5 / +27.7\u{00A0}R")
    let dollars = Money.unbroken(Money.signedUSD(-2_000)) + " / " + Money.unbroken(Money.signedUSD(110_720))
    #expect(ProtectionFigures.excursion(try marks(stop: nil)) == dollars)
    #expect(ProtectionFigures.excursion(nil) == Format.missing)
  }

  @Test("Long sums stay inside the narrowest iPhone's card", arguments: [
    DynamicTypeSize.large, .xLarge, .xxxLarge, .accessibility5,
  ])
  func fits(text: DynamicTypeSize) throws {
    let figures = ProtectionFigures(entry: 10, stop: nil, quantity: 4_000, marks: try marks(stop: nil))
      .environment(\.dynamicTypeSize, text)
    let size = UIHostingController(rootView: figures)
      .sizeThatFits(in: CGSize(width: Self.room, height: .greatestFiniteMagnitude))
    #expect(size.width <= Self.room)
  }

  @Test("The broker's last read is amber once it is an old one, red only when there was none")
  func brokerRead() {
    #expect(ProtectionSteps.brokerTone(readAt: .now, current: true) == .profit)
    #expect(ProtectionSteps.brokerTone(readAt: .now, current: false) == .warning)
    #expect(ProtectionSteps.brokerTone(readAt: nil, current: false) == .loss)
    #expect(ProtectionSteps.brokerTone(readAt: nil, current: true) == .loss)
  }
}
