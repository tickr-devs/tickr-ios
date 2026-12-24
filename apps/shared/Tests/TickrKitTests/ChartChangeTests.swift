import Foundation
import Testing

@testable import TickrKit

@Suite("Chart change")
struct ChartChangeTests {
  /// Jun 22, 2026, 09:30 in New York.
  private let start = Date(timeIntervalSince1970: 1_782_135_000)

  private func candle(open: Double) -> Candle {
    Candle(start: start, end: start.addingTimeInterval(60), open: open, high: open, low: open, close: open, volume: 0)
  }

  private func words(_ change: ChartChange, now: Date) -> String {
    var resource = change.words(now: now, locale: Locale(identifier: "en_US"))
    resource.locale = Locale(identifier: "en_US")
    return String(localized: resource)
  }

  @Test("From the previous close it is today's; else it counts from the first candle and says since when")
  func periods() throws {
    let first = candle(open: 20)
    let today = try #require(ChartChange(price: 25, first: first, day: Decimal(string: "-0.02"), oneDay: true))
    #expect(today.fraction == Decimal(string: "-0.02") && words(today, now: start) == "today")
    let day = try #require(ChartChange(price: 25, first: first, day: nil, oneDay: true))
    #expect(day.fraction == Decimal(string: "0.25") && words(day, now: start) == "since 09:30")
    #expect(day.words(now: start).key == "kit.chart.change.sinceTime")
    let range = try #require(ChartChange(price: 25, first: first, day: nil, oneDay: false))
    #expect(words(range, now: start) == "since Jun 22")
    let nextYear = start.addingTimeInterval(365 * 24 * 60 * 60)
    #expect(words(range, now: nextYear) == "since Jun 22, 2026")
    // US Spanish puts the day first, which the system's own format does not ("jun 22, 2026").
    var spanish = range.words(now: nextYear, locale: Locale(identifier: "es_US"))
    spanish.locale = Locale(identifier: "en_US")
    #expect(String(localized: spanish) == "since 22 jun 2026")
  }

  /// `swift test` reads the English defaults only; the Spanish texts are read from the catalog.
  @Test("Spanish: «desde las 09:30», «desde el 22 jun»")
  func spanishArticles() throws {
    let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().appending(path: "Sources/TickrKit/Resources/Localizable.xcstrings")
    let catalog = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let strings = try #require(catalog["strings"] as? [String: [String: Any]])
    func spanish(_ key: String) throws -> String {
      let localizations = try #require(strings[key]?["localizations"] as? [String: Any])
      let unit = try #require((localizations["es"] as? [String: Any])?["stringUnit"] as? [String: String])
      return try #require(unit["value"])
    }
    #expect(try spanish("kit.chart.change.sinceTime") == "desde las %@")
    #expect(try spanish("kit.chart.change.since") == "desde el %@")
  }

  @Test("No open to count from, no percent")
  func noOpen() {
    #expect(ChartChange(price: 25, first: candle(open: 0), day: nil, oneDay: false) == nil)
  }
}
