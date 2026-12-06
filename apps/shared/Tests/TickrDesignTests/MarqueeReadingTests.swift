import CoreGraphics
import Testing
@testable import TickrDesign

@Suite struct MarqueeReadingTests {
  /// A tap lands on the row as drawn now: shifted left, the place is further along the row.
  @Test func placeFollowsTheShift() {
    #expect(MarqueeReading.rowX(at: 10, shift: -30, width: 100) == 40)
    #expect(MarqueeReading.rowX(at: 0, shift: 0, width: 100) == 0)
  }

  /// Past the first copy's end the second copy starts the row again.
  @Test func placeWrapsIntoTheSecondCopy() {
    #expect(MarqueeReading.rowX(at: 90, shift: -50, width: 100) == 40)
  }

  @Test func noRowNoWrap() {
    #expect(MarqueeReading.rowX(at: 25, shift: -10, width: 0) == 25)
  }
}
