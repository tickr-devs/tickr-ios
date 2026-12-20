import Testing
@testable import TickrDesign

@Suite struct BaselineTintTests {
  @Test func levelStopFollowsTheLevel() {
    let closes = [10.0, 12.0, 8.0]
    #expect(BaselineTint.levelStop(closes: closes, level: 10) == 0.5)
    #expect(BaselineTint.levelStop(closes: closes, level: 12) == 0)
    #expect(BaselineTint.levelStop(closes: closes, level: 8) == 1)
    #expect(BaselineTint.levelStop(closes: closes, level: 20) == 0)
    #expect(BaselineTint.levelStop(closes: closes, level: 1) == 1)
  }

  @Test func flatOrEmptyClosesStayOneColour() {
    #expect(BaselineTint.levelStop(closes: [5, 5], level: 5) == 1)
    #expect(BaselineTint.levelStop(closes: [5, 5], level: 6) == 0)
    #expect(BaselineTint.levelStop(closes: [], level: 6) == 1)
  }
}
