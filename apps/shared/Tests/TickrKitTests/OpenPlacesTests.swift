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

  @Test("A chart opens on the period shown last, whichever layout showed it; the first on its own")
  func chartPeriodIsKept() {
    let places = OpenPlaces()
    #expect(places.chartOpens(with: .minutes(.m5)) == .minutes(.m5))
    places.chartShows(.day)
    places.chartShows(nil)
    #expect(places.chartOpens(with: .minutes(.m5)) == .day)
  }

  @Test("Only the layout shown may close what is open")
  func shownLayout() {
    let places = OpenPlaces()
    places.layout = .phone
    #expect(places.isShown(.phone) && !places.isShown(.wide))
    places.layout = .wide
    #expect(places.isShown(.wide) && !places.isShown(.phone))
  }

  @Test("A fold puts the open calendar up in the other layout once the first one's has gone, both ways")
  func calendarFollowsTheFold() {
    let places = OpenPlaces()
    places.layout = .phone
    places.setCalendar(true, from: .phone)
    places.calendarIs(up: true, in: .phone)
    #expect(places.showsCalendar(.phone) && !places.showsCalendar(.wide))
    for (from, to) in [(OpenPlaces.Layout.phone, OpenPlaces.Layout.wide), (.wide, .phone)] {
      places.layout = to
      // The first one still goes away, and says that it was closed.
      #expect(!places.showsCalendar(to))
      places.setCalendar(false, from: from)
      places.calendarIs(up: false, in: from)
      #expect(places.showsCalendar(to))
      places.calendarIs(up: true, in: to)
    }
  }

  @Test("A press on the button of a calendar that counts as open but is not seen opens it anew")
  func buttonNeverDies() async {
    let places = OpenPlaces()
    places.setCalendar(true, from: .wide)
    places.calendarIs(up: true, in: .phone)
    #expect(!places.showsCalendar(.wide))
    places.setCalendar(true, from: .wide)
    #expect(!places.calendar)
    while !places.calendar { await Task.yield() }
    #expect(places.showsCalendar(.wide))
  }

  @Test("The day marked in the calendar goes along, and is forgotten as the calendar closes")
  func markedDay() throws {
    let places = OpenPlaces()
    let day = try WireDate("2026-12-17")
    places.markCalendar(day)
    #expect(places.calendarDay == nil)
    places.setCalendar(true, from: .wide)
    places.markCalendar(day)
    places.layout = .phone
    #expect(places.calendarDay == day)
    places.setCalendar(false, from: .phone)
    #expect(places.calendarDay == nil)
  }
}
