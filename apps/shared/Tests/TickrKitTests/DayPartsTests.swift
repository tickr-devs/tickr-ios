import Foundation
import Testing
@testable import TickrKit

@Suite("What the bot has of a day")
struct DayPartsTests {
  /// A listed day, with `parts` as the bot sent them (JSON); nil leaves the key out.
  func summary(parts: String?) throws -> DaySummary {
    let sent = parts.map { ", \"parts\": \($0)" } ?? ""
    let json = """
      {"day": "2026-11-13", "trades": 0, "wins": 0, "losses": 0, "result_gross_usd": "0", "has_bars": false,
       "result_net_usd": null, "clean": \(DayCalendarTests.clean)\(sent)}
      """
    return try Wire.decoder().decode(DaySummary.self, from: Data(json.utf8))
  }

  @Test("A day has the parts the bot names; no key and null name none, so nothing is hidden")
  func parts() throws {
    let some = try summary(parts: #"["events", "a-newer-part"]"#)
    #expect(some.has(.events) && !some.has(.symbols))
    #expect(try !summary(parts: "[]").has(.events))
    #expect(try summary(parts: nil).has(.symbols))
    #expect(try summary(parts: "null").has(.symbols))
  }

  @Test("The parts are written back as they came", arguments: [nil, "null", #"["events","bars"]"#])
  func roundTrip(parts: String?) throws {
    let day = try summary(parts: parts)
    let written = try Wire.decoder().decode(DaySummary.self, from: JSONEncoder().encode(day))
    #expect(written == day)
  }
}
