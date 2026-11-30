import Foundation
import Testing
@testable import TickrKit

@Suite("A card whose own read failed: its strip's words and what it keeps showing")
struct CardStaleTests {
  let now = Date(timeIntervalSince1970: 1_800_000_000)
  let detail = "The bot's API answered 503: busy."

  @Test("While the reads answer there is no strip")
  func noStripWhileAnswering() {
    var read = CardRead()
    #expect(read.stale(.funnel, hasData: false) == nil)
    read.answered(at: now)
    #expect(read.stale(.funnel, hasData: true) == nil)
    #expect(read.keepsShown)
  }

  @Test("A failure over data this day's reads answered dates it and counts down to the next try")
  func staleOverData() throws {
    var read = CardRead()
    let shown = now.addingTimeInterval(-120)
    read.answered(at: shown)
    read.failed(detail)
    read.nextRead = now.addingTimeInterval(30)
    let stale = try #require(read.stale(.funnel, hasData: true))
    #expect(stale.shownAt == shown)
    #expect(String(localized: stale.title) == "Couldn't update the funnel")
    #expect(String(localized: stale.line(now: now)) == "Showing \(ClockText.minutes(shown)) · next try in 30 s")
    #expect(String(localized: stale.sheetTitle) == "Funnel not updated")
    #expect(stale.shownText == ClockText.minutes(shown))
    #expect(stale.detail == detail)
  }

  @Test("Without data the strip says it could not load, never a time")
  func staleWithoutData() throws {
    var read = CardRead()
    read.failed(detail)
    read.nextRead = now.addingTimeInterval(15)
    #expect(!read.keepsShown)
    let stale = try #require(read.stale(.movers, hasData: false))
    #expect(stale.shownAt == nil)
    #expect(String(localized: stale.title) == "Couldn't load fast movers")
    #expect(String(localized: stale.line(now: now)) == "No data yet today · next try in 15 s")
    #expect(stale.shownText == "—")
    // Data kept from elsewhere carries no time of this read: no "Showing" line either.
    #expect(try #require(read.stale(.model, hasData: true)).shownAt == nil)
  }

  @Test("A due try says now; one that failed says when the next automatic try is")
  func nextTry() throws {
    var read = CardRead()
    read.answered(at: now)
    read.failed(detail)
    read.nextRead = now.addingTimeInterval(-1)
    let due = try #require(read.stale(.model, hasData: true))
    #expect(due.nextTryText(now: now) == "now")
    #expect(String(localized: due.title) == "Couldn't update the watch list")
    read.nextRead = now.addingTimeInterval(14.2)
    let later = try #require(read.stale(.model, hasData: true))
    #expect(String(localized: later.stillFailing(now: now)) == "Still couldn't update it. Next automatic try in 15 s.")
    read.nextRead = nil
    let unplanned = try #require(read.stale(.model, hasData: true))
    #expect(String(localized: unplanned.stillFailing(now: now)) == "Still couldn't update it.")
    #expect(String(localized: unplanned.line(now: now)) == "Showing \(ClockText.minutes(now))")
  }

  @Test("A cancelled read keeps the failure seen before; an answer clears it")
  func cancelledAndAnswered() {
    var read = CardRead()
    read.failed(detail)
    read.failed(nil)
    #expect(read.failure == detail)
    read.answered(at: now)
    #expect(read.failure == nil)
  }

  @Test("A read started by a press that finishes in time counts as answered")
  @MainActor
  func manualReadLimit() async {
    #expect(await ManualRead.limited {})
  }
}
