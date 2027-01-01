import SwiftUI
import Testing
@testable import TickrDesign

/// A count bumps only when it rises: one bump per real rise, none when it falls or stays.
@Suite struct EventMotionTests {
  @Test(arguments: [(3, 4, true), (3, 9, true), (4, 4, false), (4, 3, false), (1, 0, false)])
  func countBumpsOnlyOnARise(old: Int, new: Int, bumps: Bool) {
    #expect(CountBump.rises(from: old, to: new) == bumps)
  }

  @Test("A figure counts up as its page opens, not on a page the other layout had open; a new value always counts")
  func figureOfACarriedPageStands() {
    let entrance = Tokens.Motion.fill
    let day = 129.31
    #expect(FigureCount.motion(counted: Double?.none, stands: false, entrance: entrance) == entrance)
    #expect(FigureCount.motion(counted: Double?.none, stands: true, entrance: entrance) == nil)
    #expect(FigureCount.motion(counted: 120.0, stands: true, entrance: entrance) == Tokens.Motion.live)
    #expect(FigureCount.motion(counted: 0.0, stands: true, entrance: entrance) == Tokens.Motion.live, "a day at zero counts on")
    #expect(FigureCount.drawn(nil, of: day, stands: false) == 0)
    #expect(FigureCount.drawn(nil, of: day, stands: true) == day, "no zero on screen before the first count")
    #expect(FigureCount.drawn(120, of: day, stands: true) == 120, "counting on to a new value")
    #expect(FigureCount.drawn(0, of: day, stands: true) == 0, "from zero too")
  }
}
