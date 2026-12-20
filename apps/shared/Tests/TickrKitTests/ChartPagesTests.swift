import Foundation
import Testing
@testable import TickrKit

@Suite("Older chart pages joined in front of the newer ones")
struct ChartPagesTests {
  /// A daily chart-v1 page of ABCD with one bar per start, its `before` and `next_before`.
  func page(_ starts: [String], before: String? = nil, next: String?, symbol: String = "ABCD") throws -> ChartV1 {
    let items = starts.map { start in
      """
      {"start": "\(start)", "open": "10", "high": "10", "low": "10", "close": "10", "volume": "100",
       "extended": false}
      """
    }
    let quoted = { (date: String?) in date.map { "\"\($0)\"" } ?? "null" }
    let json = """
      {"symbol": "\(symbol)", "interval": "1d", "range": "1y", "source": "massive", "cached_at": null,
       "cause": null, "bars": [\(items.joined(separator: ","))], "before": \(quoted(before)),
       "next_before": \(quoted(next)), "api_version": 1}
      """
    return try Wire.decoder().decode(ChartV1.self, from: Data(json.utf8))
  }

  static let day1 = "2025-01-02T05:00:00.000Z"
  static let day2 = "2025-01-03T05:00:00.000Z"
  static let day3 = "2025-01-06T05:00:00.000Z"
  static let day4 = "2025-01-07T05:00:00.000Z"

  @Test("An older page goes in front, overlap dropped, and its next_before carries the paging on")
  func olderPage() throws {
    let newest = try page([Self.day3, Self.day4], next: "2025-01-06")
    let older = try page([Self.day1, Self.day2, Self.day3], before: "2025-01-06", next: "2024-01-02")
    let joined = try #require(newest.prepending(older))
    #expect(joined.bars.map(\.start) == [try WireTime(Self.day1), try WireTime(Self.day2), try WireTime(Self.day3),
      try WireTime(Self.day4)])
    #expect(joined.nextBefore == (try WireDate("2024-01-02")))
    #expect(joined.before == nil)
  }

  @Test("An empty older page ends the paging")
  func emptyOlderPage() throws {
    let newest = try page([Self.day3, Self.day4], next: "2025-01-06")
    let older = try page([], before: "2025-01-06", next: nil)
    let joined = try #require(newest.prepending(older))
    #expect(joined.bars.count == 2)
    #expect(joined.nextBefore == nil)
  }

  @Test("A fresh newest page keeps the pages read before it, and their paging")
  func freshNewestPage() throws {
    let kept = try page([Self.day1, Self.day2, Self.day3], next: "2024-01-02")
    let fresh = try page([Self.day3, Self.day4], next: "2025-01-06")
    let joined = try #require(fresh.prepending(kept))
    #expect(joined.bars.count == 4)
    #expect(joined.nextBefore == (try WireDate("2024-01-02")))
    // Kept candles no older than the fresh page add nothing and leave its paging.
    let same = try #require(fresh.prepending(try page([Self.day3, Self.day4], next: "2025-01-06")))
    #expect(same == fresh)
  }

  @Test("Another symbol never joins")
  func otherSymbol() throws {
    let newest = try page([Self.day3], next: "2025-01-06")
    #expect(newest.prepending(try page([Self.day1], before: "2025-01-06", next: nil, symbol: "WXYZ")) == nil)
  }
}
