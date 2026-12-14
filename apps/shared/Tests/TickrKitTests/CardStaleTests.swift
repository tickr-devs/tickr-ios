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

  @Test("A failure over data this day's reads answered dates it and says the rest is live")
  func staleOverData() throws {
    var read = CardRead()
    let shown = now.addingTimeInterval(-120)
    read.answered(at: shown)
    read.failed(detail)
    let stale = try #require(read.stale(.funnel, hasData: true))
    #expect(stale.shownAt == shown)
    #expect(String(localized: stale.title) == "The bot could not build the funnel")
    #expect(String(localized: stale.line) == "Showing \(ClockText.minutes(shown)) · the rest of the screen is live")
    #expect(String(localized: stale.sheetTitle) == "Funnel not updated")
    #expect(stale.shownText == ClockText.minutes(shown))
    #expect(stale.detail == detail)
  }

  @Test("Without data the strip names no time")
  func staleWithoutData() throws {
    var read = CardRead()
    read.failed(detail)
    #expect(!read.keepsShown)
    let stale = try #require(read.stale(.movers, hasData: false))
    #expect(stale.shownAt == nil)
    #expect(String(localized: stale.title) == "The bot could not build fast movers")
    #expect(String(localized: stale.line) == "The rest of the screen is live")
    #expect(stale.shownText == "—")
    // Data kept from elsewhere carries no time of this read: no "Showing" line either.
    #expect(try #require(read.stale(.model, hasData: true)).shownAt == nil)
    #expect(String(localized: CardStale.askAgain) == "Ask again")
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
