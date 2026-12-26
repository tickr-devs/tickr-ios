import Foundation
import Testing
@testable import TickrKit

/// The wait for the turn of the day in New York.
@Suite("The turn of the day") struct DayTurnTests {
  static let hour: TimeInterval = 3_600

  @Test("The wait ends at New York's midnight, also over a change of the clocks", arguments: [
    ("2026-11-17T03:00:00.000Z", 2.0), ("2026-11-01T04:00:00.000Z", 25.0), ("2026-03-08T05:00:00.000Z", 23.0),
  ])
  func wait(from now: String, hours: Double) throws {
    #expect(DayTurn.wait(from: try WireTime(now).date) == hours * Self.hour)
  }

  @Test("Just short of midnight the wait is short, never none")
  func leastWait() throws {
    #expect(DayTurn.wait(from: try WireTime("2026-11-17T04:59:59.900Z").date) == DayTurn.leastWait)
  }

  @Test("A day that turned while nothing ran is seen at once; without a listener it ends")
  @MainActor func follows() async {
    var turns = 0
    await DayTurn.follow {
      turns += 1
      return nil
    }
    #expect(turns == 1)
  }
}
