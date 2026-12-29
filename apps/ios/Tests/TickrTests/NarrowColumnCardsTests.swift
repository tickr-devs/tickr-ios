import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

/// Home's position cards and Activity's day card in the narrow column a folded Duo in landscape gives them.
@MainActor
@Suite struct NarrowColumnCardsTests {
  /// Width of a card in one of the two columns, in points.
  private static let column: CGFloat = 281
  /// What rounding a size to the screen's pixels may add, in points.
  private static let rounding: CGFloat = 1

  private func size(_ view: some View, width: CGFloat = column) -> CGSize {
    UIHostingController(rootView: view.environment(\.dynamicTypeSize, .large))
      .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
  }

  @Test("A position's card is no wider than its column, whatever its result", arguments: [636, 10_924, 1_234_567] as [Decimal])
  func positionCard(result: Decimal) throws {
    let status = try fixture(StatusV1.self, "status-v1.example.json")
    let position = try #require(status.positions.first)
    let quote = try #require(try fixture(QuotesResponseV1.self, "quotes-response-v1.json").quotes.quotes.first)
    let price = try #require(LivePrice(quote: quote, now: quote.quotedAt.date, maxAgeSeconds: 60))
    let marks = PositionMarks(live: price, entry: price.bid - result, stop: nil, quantity: 1)
    let card = HomePositionRow(position: position, status: status, marks: marks).environment(AppModel())
    #expect(size(card).width <= Self.column + Self.rounding)
  }

  @Test("The day's result stays on one line beside its curve", arguments: [14_444.25, -14_444.25] as [Decimal])
  func dayCard(result: Decimal) {
    func card(_ result: Decimal) -> DayCard {
      let tally = DayFigures.Tally(closed: 3, wins: 2, losses: 1, open: 2)
      return DayCard(label: "Today", live: true, figures: DayFigures(result: result,
        counts: L10n.Activity.pastCounts(3, 2, 1), tally: tally, curve: [0, 12, -4, 42.5]))
    }
    #expect(size(card(result)).height <= size(card(1)).height + Self.rounding)
  }
}
