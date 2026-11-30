import Testing
@testable import TickrDesign

/// A screen's entrance: the first items rise one after another, the rest with the last of them,
/// so the whole screen lands in about half a second however long its list.
struct RiseTests {
  @Test func itemsRiseOneStepApartThenTogether() {
    #expect(Rise.stepDelay(0) == 0)
    #expect(Rise.stepDelay(1) == Tokens.Motion.stagger)
    let last = Rise.stepDelay(Tokens.Motion.staggeredItems - 1)
    #expect(Rise.stepDelay(Tokens.Motion.staggeredItems) == last)
    #expect(Rise.stepDelay(Tokens.Motion.staggeredItems * Tokens.Motion.staggeredItems) == last)
  }

  @Test func theWholeEntranceTakesAboutHalfASecond() {
    let lastDelay = Rise.stepDelay(.max)
    #expect(lastDelay + Tokens.Motion.entranceSeconds <= Tokens.Motion.screenEntranceSeconds)
  }
}
