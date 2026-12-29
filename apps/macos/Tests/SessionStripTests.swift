import Foundation
import Testing
import TickrKit
@testable import TickrScreens

/// The session strip marks as "not traded" only the hours the bot does not trade, as `/jobs` has them.
@MainActor
@Suite struct SessionStripTests {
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

  private func hint(firstEntry: String?, flatten: String) throws -> String? {
    SessionStrip.untradedHint(try span(firstEntry: firstEntry, flatten: flatten)).map { String(localized: $0) }
  }

  @Test("The mark names the hours that are not traded, and is gone when both are or nobody says")
  func untraded() throws {
    #expect(try hint(firstEntry: Self.early, flatten: Self.evening) == nil)
    #expect(try hint(firstEntry: nil, flatten: Self.evening) == nil)
    #expect(try hint(firstEntry: Self.early, flatten: Self.beforeClose)
      == String(localized: L10n.Settings.notTradedAfterHours))
    #expect(try hint(firstEntry: Self.atOpen, flatten: Self.evening)
      == String(localized: L10n.Settings.notTradedPreMarket))
    #expect(try hint(firstEntry: Self.atOpen, flatten: Self.beforeClose)
      == String(localized: L10n.Settings.notTradedHint))
  }
}
