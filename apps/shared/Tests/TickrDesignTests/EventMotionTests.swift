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
    #expect(FigureCount.motion(first: true, stands: false, entrance: entrance) == entrance)
    #expect(FigureCount.motion(first: true, stands: true, entrance: entrance) == nil)
    #expect(FigureCount.motion(first: false, stands: true, entrance: entrance) == Tokens.Motion.live)
    #expect(FigureCount.drawn(nil, of: 129.31, stands: false) == 0)
    #expect(FigureCount.drawn(nil, of: 129.31, stands: true) == 129.31, "no zero on screen before the first count")
    #expect(FigureCount.drawn(120, of: 129.31, stands: true) == 120, "counting on to a new value")
  }
}
