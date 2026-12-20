import Foundation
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

@Suite struct BaselineCrossingTests {
  private let start = Date(timeIntervalSinceReferenceDate: 0)

  @Test func aPointIsAddedWhereTheLineCrossesTheLevel() {
    let closes = [(start, 12.0), (start.addingTimeInterval(60), 8.0), (start.addingTimeInterval(120), 9.0)]
    let points = BaselineTint.crossings(closes.map { (time: $0.0, price: $0.1) }, level: 10)
    #expect(points.map(\.price) == [12, 10, 8, 9])
    #expect(points[1].time == start.addingTimeInterval(30))
  }

  @Test func touchingTheLevelAddsNothing() {
    let closes = [(start, 12.0), (start.addingTimeInterval(60), 10.0), (start.addingTimeInterval(120), 8.0)]
    let points = BaselineTint.crossings(closes.map { (time: $0.0, price: $0.1) }, level: 10)
    #expect(points.map(\.price) == [12, 10, 8])
  }
}
