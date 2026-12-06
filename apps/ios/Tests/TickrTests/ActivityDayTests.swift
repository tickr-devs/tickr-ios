import Foundation
import Testing
@testable import Tickr
import TickrKit

/// A picked past day on Activity shows only its own trades.
@MainActor
@Suite struct ActivityDayTests {
  @Test func theAskedDaysDocumentLoads() throws {
    let day = try fixture(DayV1.self, "day-v1.json")
    #expect(ActivityModel.phase(of: day, asked: day.day) == .loaded)
  }

  @Test func anotherDaysDocumentIsRefusedWithBothDays() throws {
    let day = try fixture(DayV1.self, "day-v1.empty.json")
    let asked = try WireDate("2026-11-16")
    guard case .failed(let cause) = ActivityModel.phase(of: day, asked: asked) else {
      Issue.record("another day's document loaded")
      return
    }
    #expect(cause.contains(asked.text))
    #expect(cause.contains(day.day.text))
  }
}

/// One shown day for every tab (Home stepped to yesterday while every
/// other tab stayed on today).
@MainActor
@Suite struct SharedDayTests {
  @Test func todayIsShownUntilADayIsPicked() {
    let app = AppModel()
    #expect(app.isLive)
    #expect(app.shownDay == app.today)
  }

  @Test func aPickedDayIsTheShownDayAndItsPartsStartEmpty() throws {
    let app = AppModel()
    let past = try WireDate("2026-11-13")
    app.selectedDay = past
    #expect(!app.isLive)
    #expect(app.shownDay == past)
    // Nothing of the day shown before stays under the new one.
    #expect(app.flow == nil && app.symbols == nil && app.movers == nil && app.skipped == nil)
    #expect(app.flowPending)
    app.selectedDay = nil
    #expect(app.isLive)
  }

  /// A tap on Home's ticker opens Activity on today at the event, asks once to bring its line
  /// into view, and another tab ends the mark.
  @Test func aTickerTapOpensActivityOnToday() throws {
    let app = AppModel()
    app.selectedDay = try WireDate("2026-11-13")
    let event = Board.Event(id: "trade-0-enter", time: Date(), tag: "", text: "ABCD", tone: .teal)
    app.showInActivity(event)
    #expect(app.selectedDay == nil && app.selectedTab == .activity)
    #expect(app.journalFocus == event && app.journalReveal)
    app.journalRevealed()
    #expect(app.journalFocus == event && !app.journalReveal)
    app.selectedTab = .home
    #expect(app.journalFocus == nil && !app.journalReveal)
  }
}

/// The Lab's active strategy follows the shown day: a recorded day's figures come from its own
/// record, never from the status's session.
@Suite struct LabActiveDayTests {
  @Test func aRecordedDayIsDrawnFromItsRecord() throws {
    let status = try fixture(StatusV1.self, "status-v1.example.json")
    let day = try fixture(DayV1.self, "day-v1.json")
    let active = ActiveDay(status: status, past: day, open: ["ABCD": 1])
    #expect(active.recordedDay == day.day)
    #expect(active.total == day.resultUsd.value)
    #expect(active.open == 0)
    #expect(active.closes.count == day.trades.count)
  }

  @Test func theLiveSessionIsDrawnFromTheStatus() throws {
    let status = try fixture(StatusV1.self, "status-v1.example.json")
    let active = ActiveDay(status: status, past: nil, open: [:])
    #expect(active.recordedDay == nil)
    // No current price for an open position: no result yet ("—"), never the closed trades alone.
    #expect(active.total == nil)
    // ABCD open at +16.10 on top of the closed trades' -1.67.
    let marked = ActiveDay(status: status, past: nil, open: ["ABCD": Decimal(string: "16.10")!])
    #expect(marked.total == Decimal(string: "14.43"))
    #expect(active.open == status.positions.count)
    #expect(active.name == status.strategy.name)
  }
}
