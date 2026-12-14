import Foundation
import Testing
@testable import TickrKit

@Suite("Trading day calendar cells")
struct DayPickTests {
  func summary(_ day: String, result: String, session: String? = "regular", verdict: String = "clean") throws
    -> DaySummary {
    let clean = """
      {"verdict": "\(verdict)", "cause": null, "causes": [], "reconcile_rows": 1, "first_reconcile_at": null,
       "last_reconcile_at": null, "day_end_seq": 1}
      """
    var row = DaySummary(day: try WireDate(day), trades: 2, wins: 1, losses: 1,
      resultGrossUsd: try DecimalString(result), hasBars: true,
      clean: try Wire.decoder().decode(CleanDay.self, from: Data(clean.utf8)), resultNetUsd: nil)
    row.sessionCode = session
    return row
  }

  @Test("The last session skips a closed day the bot ran on; an unknown session counts as trading")
  func lastSession() throws {
    let sunday = try summary("2026-12-13", result: "0", session: "none")
    let friday = try summary("2026-12-11", result: "12.50")
    let unknown = try summary("2026-12-10", result: "1", session: nil)
    #expect([sunday, friday].lastSession == friday)
    #expect([sunday, friday].isClosed(sunday.day))
    #expect(![sunday, friday].isClosed(friday.day))
    #expect(![friday].isClosed(sunday.day))
    #expect([unknown].lastSession == unknown)
    #expect([sunday].lastSession == nil)
  }

  @Test("A recorded day, a half day, a closed day, today, the next session and an empty day")
  func kinds() throws {
    let today = try WireDate("2026-11-27")
    let next = try WireDate("2026-11-30")
    let regular = try summary("2026-11-24", result: "17.40")
    let half = try summary("2026-11-28", result: "-3", session: "half")
    let closed = try summary("2026-11-26", result: "0", session: "none")
    #expect(DayPick.kind(regular.day, summary: regular, today: today, next: next) == .recorded(regular, half: false))
    #expect(DayPick.kind(half.day, summary: half, today: today, next: next) == .recorded(half, half: true))
    #expect(DayPick.kind(closed.day, summary: closed, today: today, next: next) == .closed)
    #expect(DayPick.kind(today, summary: nil, today: today, next: next) == .today)
    #expect(DayPick.kind(next, summary: nil, today: today, next: next) == .next)
    #expect(DayPick.kind(try WireDate("2026-12-01"), summary: nil, today: today, next: next) == .empty)
    // A next session that is not ahead of today is never drawn as next.
    #expect(DayPick.kind(try WireDate("2026-11-20"), summary: nil, today: today,
      next: try WireDate("2026-11-20")) == .empty)
  }

  @Test("A calendar of given days picks only them, recorded or not")
  func onlyGivenDays() throws {
    let today = try WireDate("2026-11-27")
    let recorded = try summary("2026-11-24", result: "17.40")
    let closed = try summary("2026-11-26", result: "0", session: "none")
    let unrecorded = try WireDate("2026-11-23")
    let only: Set<WireDate> = [recorded.day, unrecorded]
    #expect(DayPick.kind(recorded.day, summary: recorded, today: today, next: nil, only: only)
      == .recorded(recorded, half: false))
    #expect(DayPick.kind(unrecorded, summary: nil, today: today, next: nil, only: only) == .available)
    // Today and a recorded day outside the given ones can't be picked.
    #expect(DayPick.kind(today, summary: nil, today: today, next: nil, only: only) == .empty)
    #expect(DayPick.kind(try WireDate("2026-11-20"), summary: recorded, today: today, next: nil, only: [unrecorded])
      == .empty)
    #expect(DayPick.kind(closed.day, summary: closed, today: today, next: nil, only: only) == .closed)
  }

  @Test("The last trading day is the newest open day before today")
  func lastTradingDay() throws {
    let days = [
      try summary("2026-11-27", result: "1"),
      try summary("2026-11-26", result: "0", session: "none"),
      try summary("2026-11-25", result: "5"),
    ]
    #expect(DayPick.lastTradingDay(days, before: try WireDate("2026-11-27"))?.text == "2026-11-25")
    #expect(DayPick.lastTradingDay([], before: try WireDate("2026-11-27")) == nil)
  }

  @Test("The tint grows with the result's size, from the least to the most")
  func tint() {
    #expect(DayPick.tint(0, largest: 100) == DayPick.leastTint)
    #expect(DayPick.tint(-100, largest: 100) == DayPick.mostTint)
    #expect(abs(DayPick.tint(50, largest: 100) - (DayPick.leastTint + DayPick.mostTint) / 2) < 1e-9)
    #expect(DayPick.tint(5, largest: 0) == DayPick.leastTint)
  }

  @Test("A month's largest result and its count leave closed days out")
  func monthFigures() throws {
    let month = DayCalendar.Month(year: 2026, month: 11)
    let days = [
      try summary("2026-11-24", result: "-92.02"),
      try summary("2026-11-25", result: "40"),
      try summary("2026-11-26", result: "500", session: "none"),
      try summary("2026-10-30", result: "900"),
    ]
    #expect(DayPick.largest(in: month, days: days) == Decimal(string: "92.02"))
    #expect(DayPick.recordedDays(in: month, days: days) == 2)
  }
}
