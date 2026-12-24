import Foundation
import Testing
@testable import TickrKit

@Suite("The daily loss limit a day traded under")
struct DayLimitTests {
  /// The fixture's day with `limit` as the bot sent it (JSON); nil leaves the key out.
  func day(limit: String?) throws -> DayV1 {
    var raw = try #require(try JSONSerialization.jsonObject(with: fixture("day-v1.json")) as? [String: Any])
    raw["max_daily_loss_usd"] = try limit.map {
      try JSONSerialization.jsonObject(with: Data($0.utf8), options: .fragmentsAllowed)
    }
    return try Wire.decoder().decode(DayV1.self, from: JSONSerialization.data(withJSONObject: raw))
  }

  @Test("It is the bot's, or nil when not recorded, and is written back as it came",
    arguments: [nil, "null", #""5000.00""#])
  func limit(sent: String?) throws {
    let day = try day(limit: sent)
    #expect(day.maxDailyLossUsd?.value == (sent?.contains("5000") == true ? 5000 : nil))
    #expect(day.limitSent == (sent != nil))
    #expect(try Wire.decoder().decode(DayV1.self, from: JSONEncoder().encode(day)) == day)
  }
}
