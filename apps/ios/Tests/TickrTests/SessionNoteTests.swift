import Foundation
import Testing
@testable import Tickr
import TickrKit

/// The session card's note says which of the extended hours the bot trades, as `/jobs` has it.
@MainActor
@Suite struct SessionNoteTests {
  /// Monday Nov 16, 04:00 to 20:00 New York, with the bot's own first entry and flatten.
  private func span(firstEntry: String?, flatten: String) throws -> SessionSpan {
    var times = [
      "day": "2026-11-16", "regular_open": "2026-11-16T14:30:00.000Z", "regular_close": "2026-11-16T21:00:00.000Z",
      "premarket_open": "2026-11-16T09:00:00.000Z", "extended_close": "2026-11-17T01:00:00.000Z",
      "last_entry_at": "2026-11-16T20:35:00.000Z", "flatten_at": flatten,
    ]
    times["first_entry_at"] = firstEntry
    return SessionSpan(
      try Wire.decoder().decode(SessionTimesV1.self, from: JSONSerialization.data(withJSONObject: times)))
  }

  private static let early = "2026-11-16T09:00:00.000Z"
  private static let atOpen = "2026-11-16T14:30:00.000Z"
  private static let beforeClose = "2026-11-16T20:45:00.000Z"
  private static let evening = "2026-11-17T00:49:00.000Z"

  private func words(_ span: SessionSpan?) -> String { String(localized: SessionSection.note(span)) }

  @Test("The note follows the bot's first entry and flatten")
  func noteFollowsTheBot() throws {
    #expect(try words(span(firstEntry: Self.early, flatten: Self.evening))
      == String(localized: L10n.Settings.sessionFooterAll))
    #expect(try words(span(firstEntry: Self.early, flatten: Self.beforeClose))
      == String(localized: L10n.Settings.sessionFooterPreMarket))
    #expect(try words(span(firstEntry: Self.atOpen, flatten: Self.evening))
      == String(localized: L10n.Settings.sessionFooterAfterHours))
    #expect(try words(span(firstEntry: Self.atOpen, flatten: Self.beforeClose))
      == String(localized: L10n.Settings.sessionFooterRegular))
  }

  @Test("Without a session, or from an older bot, the note says nothing about the extended hours")
  func unknown() throws {
    let plain = String(localized: L10n.Settings.sessionFooter)
    #expect(words(nil) == plain)
    #expect(try words(span(firstEntry: nil, flatten: Self.evening)) == plain)
  }

  @Test("Without a session the card says why, that the read failed, or that nothing is known yet: never nothing")
  func withoutASession() throws {
    let times = try #require(try fixture(JobsV1.self, "jobs-v1.json").session)
    #expect(SessionSection.Shown(times, cause: nil, error: nil) == .session(times))
    #expect(SessionSection.Shown(nil, cause: "weekend", error: nil) == .none(cause: "weekend"))
    #expect(SessionSection.Shown(nil, cause: nil, error: "timed out") == .failed("timed out"))
    #expect(SessionSection.Shown(nil, cause: nil, error: nil) == .unknown)
  }
}
