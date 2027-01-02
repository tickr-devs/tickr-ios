import Foundation
import Testing
@testable import TickrKit

@Suite("Backtest's money line and period")
struct BacktestResultTests {
  private func run() throws -> BacktestRunV1 { try decoded(BacktestRunV1.self, "backtest-run-v1.json") }

  private func decoded<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
    try JSONDecoder().decode(type, from: fixture(name))
  }

  @Test("The line starts at zero, moves forward and ends at the run's total")
  func line() throws {
    let run = try run(), curve = BacktestCurve(run)
    #expect(curve.points.first == .init(at: 0, total: 0))
    #expect(curve.points.count == run.curve.count + 1)
    #expect(zip(curve.points, curve.points.dropFirst()).allSatisfy { $0.at <= $1.at })
    #expect(curve.points.allSatisfy { (0...Double(run.days.count)).contains($0.at) })
    #expect(curve.points.last?.total == run.summary.netUsd.double)
  }

  private func days(_ numbers: ClosedRange<Int>) throws -> [WireDate] {
    try numbers.map { try WireDate("2024-01-" + ($0 < 10 ? "0" : "") + "\($0)") }
  }

  @Test("Two presses in either order choose a period; a third starts a new one")
  func presses() throws {
    let days = try days(2...5)
    var period = try #require(BacktestPeriod(days: days, first: nil, last: nil))
    #expect(period.first == days[3] && period.last == days[3])
    period.press(days[2])
    #expect(period.half && period.first == days[2] && period.last == days[2])
    period.press(days[0])
    #expect(!period.half && period.first == days[0] && period.last == days[2])
    #expect(period.holds(days[1]) && !period.holds(days[3]))
    period.press(days[1])
    #expect(period.half && period.first == days[1] && period.last == days[1])
  }

  @Test("A day without history is not taken, and no history gives no period")
  func unknownDay() throws {
    var period = try #require(BacktestPeriod(days: try days(2...5), first: nil, last: nil))
    let before = period
    period.press(try WireDate("2024-01-09"))
    #expect(period == before)
    #expect(BacktestPeriod(days: [], first: nil, last: nil) == nil)
  }

  @Test("A quick choice takes the newest days and is recognised")
  func quick() throws {
    let days = try days(2...9)
    var period = try #require(BacktestPeriod(days: days, first: nil, last: nil))
    period.takeLast(5)
    #expect(period.first == days[3] && period.last == days[7] && period.quickChoice == 5)
    period.press(days[0])
    period.press(days[1])
    #expect(period.quickChoice == nil)
  }
}
