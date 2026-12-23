import Foundation
import Testing
@testable import TickrKit

@MainActor
@Suite("What stays open across a fold")
struct OpenPlacesTests {
  @Test("The search is kept with the Symbols screen, from tab to tab, and forgotten as it closes")
  func searchEndsWithItsScreen() {
    let places = OpenPlaces()
    places.symbolsTab = .stage(.screeners)
    places.symbolsSearch = "AB"
    places.symbolsTab = .fastMovers
    #expect(places.symbolsSearch == "AB")
    places.symbolsTab = nil
    #expect(places.symbolsSearch.isEmpty)
  }

  @Test("Only the layout shown may close what is open")
  func shownLayout() {
    let places = OpenPlaces()
    places.layout = .phone
    #expect(places.isShown(.phone) && !places.isShown(.wide))
    places.layout = .wide
    #expect(places.isShown(.wide) && !places.isShown(.phone))
  }

  @Test("A trade has one name in the day's document, whichever screens read it")
  func tradeKey() throws {
    let trade = try #require(try Wire.decoder().decode(DayV1.self, from: fixture("day-v1.json")).trades.first)
    #expect(trade.key == OpenPlaces.TradeKey(symbol: trade.symbol, openedAt: trade.openedAt.date))
  }
}
