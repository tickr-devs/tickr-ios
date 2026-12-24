import Foundation
import Testing
@testable import TickrKit

@Suite("Position marks from bars")
struct PositionMarksTests {
  /// A bar starting `minute` minutes past 15:00 UTC.
  func bar(_ minute: Int, low: String, high: String, close: String) throws -> BarV1 {
    let json = """
      {"start": "2026-11-16T15:\(String(format: "%02d", minute)):00.000Z", "open": "\(close)",
       "high": "\(high)", "low": "\(low)", "close": "\(close)", "volume": "100"}
      """
    return try Wire.decoder().decode(BarV1.self, from: Data(json.utf8))
  }

  func time(_ minute: Int, second: Int = 0) throws -> Date {
    try Wire.decoder().decode(WireTime.self,
      from: Data("\"2026-11-16T15:\(String(format: "%02d", minute)):\(String(format: "%02d", second)).000Z\"".utf8)).date
  }

  @Test("Bars from the fill's minute on give the last price, result, R, MAE and MFE")
  func marks() throws {
    let bars = [
      try bar(0, low: "9.00", high: "12.00", close: "9.50"),
      try bar(1, low: "9.80", high: "10.20", close: "10.10"),
      try bar(2, low: "9.70", high: "10.60", close: "10.40"),
    ]
    let marks = try #require(PositionMarks(bars: bars, entry: 10, stop: Decimal(string: "9.50"), quantity: 100,
      openedAt: try time(1, second: 30)))
    #expect(marks.last == Decimal(string: "10.40"))
    #expect(marks.unrealized == 40)
    #expect(marks.resultR == Decimal(string: "0.8"))
    #expect(marks.adverse == Decimal(string: "-0.30"))
    #expect(marks.favorable == Decimal(string: "0.60"))
    #expect(marks.adverseR == Decimal(string: "-0.6"))
    #expect(marks.favorableR == Decimal(string: "1.2"))
    // The line starts at the entry fill, then one close per bar since the open.
    #expect(marks.closes == [10, Decimal(string: "10.10")!, Decimal(string: "10.40")!])
  }

  @Test("Marks are current only while the newest bar closed within the stale limit")
  func freshness() throws {
    let bars = [try bar(2, low: "9.70", high: "10.60", close: "10.40")]
    let marks = try #require(PositionMarks(bars: bars, entry: 10, stop: 9, quantity: 1, openedAt: try time(2)))
    // The bar 15:02 closes at 15:03:00; the next one, 15:03, cannot be captured before 15:04:00.
    #expect(marks.isFresh(now: try time(4, second: 30), staleSeconds: 30))
    #expect(!marks.isFresh(now: try time(4, second: 31), staleSeconds: 30))
  }

  @Test("No R without a stop below the entry; no marks without a bar since the open")
  func undefined() throws {
    let bars = [try bar(0, low: "10.50", high: "11.00", close: "10.80")]
    let marks = try #require(PositionMarks(bars: bars, entry: 10, stop: nil, quantity: 1, openedAt: try time(0)))
    #expect(marks.resultR == nil)
    #expect(marks.adverse == 0)
    // One bar after the fill already draws a line: from the entry to its close.
    #expect(marks.closes == [10, Decimal(string: "10.80")!])
    #expect(PositionMarks(bars: bars, entry: 10, stop: 9, quantity: 1, openedAt: try time(5)) == nil)
  }

  @Test("The live bid replaces the last close: result, R and extremes follow it, the line ends at it")
  func live() throws {
    let bars = [try bar(1, low: "9.80", high: "10.20", close: "10.10")]
    let marks = try #require(PositionMarks(bars: bars, entry: 10, stop: Decimal(string: "9.50"), quantity: 100,
      openedAt: try time(1)))
    #expect(!marks.isLive)
    let quote = try fixtureQuote("ABCD")
    let price = try #require(LivePrice(quote: quote, now: quote.quotedAt.date.addingTimeInterval(1), maxAgeSeconds: 60))
    #expect(price.bid == Decimal(string: "12.50"))
    #expect(price.ask == Decimal(string: "12.52"))
    let now = marks.live(price)
    #expect(now.isLive)
    #expect(now.last == price.bid)
    #expect(now.lastAt == price.quotedAt)
    #expect(now.unrealized == 250)
    #expect(now.resultR == 5)
    #expect(now.high == price.bid)
    #expect(now.favorable == Decimal(string: "2.50"))
    #expect(now.closes == marks.closes + [price.bid])
    // Live marks are current whatever the bars' age.
    #expect(now.isFresh(now: try time(30), staleSeconds: 0))
    #expect(marks.live(nil) == marks)
  }

  @Test("Sold in parts, or with a moved stop, since the bars were read: the result and R are for what is held now")
  func held() throws {
    let bars = [try bar(1, low: "9.80", high: "10.60", close: "10.40")]
    let read = try #require(PositionMarks(bars: bars, entry: 10, stop: 9, quantity: 100, openedAt: try time(1)))
    let now = read.held(entry: 10, stop: Decimal(string: "9.80"), quantity: 30)
    #expect(now.unrealized == 12)
    #expect(now.resultR == 2)
    // The price, its age, the extremes and the line are the bars' still.
    #expect(now.last == read.last && now.lastAt == read.lastAt && now.isLive == read.isLive)
    #expect(now.low == read.low && now.high == read.high && now.closes == read.closes)
    #expect(read.held(entry: 10, stop: 9, quantity: 100) == read)
  }

  @Test("Before any bar the live bid alone gives the price, result and R, with no line or extremes")
  func liveWithoutBars() throws {
    let quote = try fixtureQuote("ABCD")
    let price = try #require(LivePrice(quote: quote, now: quote.quotedAt.date.addingTimeInterval(1), maxAgeSeconds: 60))
    let marks = PositionMarks(live: price, entry: 10, stop: Decimal(string: "9.50"), quantity: 100)
    #expect(marks.isLive)
    #expect(marks.last == price.bid)
    #expect(marks.unrealized == 250)
    #expect(marks.resultR == 5)
    #expect(marks.closes.isEmpty)
    #expect(marks.low == nil && marks.high == nil)
    #expect(marks.adverse == nil && marks.favorable == nil)
    #expect(marks.adverseR == nil && marks.favorableR == nil)
    #expect(marks.isFresh(now: try time(30), staleSeconds: 0))
  }

  @Test("A quote is live up to the configured age, never past it, and never without a limit")
  func liveAge() throws {
    let quote = try fixtureQuote("ABCD")
    let quoted = quote.quotedAt.date
    #expect(LivePrice(quote: quote, now: quoted.addingTimeInterval(60), maxAgeSeconds: 60) != nil)
    #expect(LivePrice(quote: quote, now: quoted.addingTimeInterval(61), maxAgeSeconds: 60) == nil)
    // No limit from an older API: no quote is live. No quote: no price.
    #expect(LivePrice(quote: quote, now: quoted, maxAgeSeconds: nil) == nil)
    #expect(LivePrice(quote: nil, now: quoted, maxAgeSeconds: 60) == nil)
  }

  @Test("An unchanged quote stays live while the stream delivers, and none is live once it stops")
  func liveWhileStreamDelivers() throws {
    let quote = try fixtureQuote("EFGH")  // quoted two minutes before the stream's last delivery
    let received = try #require(Wire.decoder().decode(QuotesResponseV1.self, from: fixture("quotes-response-v1.json"))
      .quotes.streamReceivedAt?.date)
    let later = received.addingTimeInterval(1)
    let stream = StreamTimes(receivedAt: received)
    #expect(LivePrice(quote: quote, now: later, maxAgeSeconds: 60, stream: stream) != nil)
    #expect(LivePrice(quote: quote, now: received.addingTimeInterval(61), maxAgeSeconds: 60, stream: stream) == nil)
    // Without the stream's receipt (an older bot) the quote's own age decides.
    #expect(LivePrice(quote: quote, now: later, maxAgeSeconds: 60) == nil)
    // Received before the stream last came up: it predates a gap, never live, however fresh the
    // stream's other quotes are.
    let reconnected = StreamTimes(receivedAt: received, connectedAt: quote.receivedAt.date.addingTimeInterval(1))
    #expect(LivePrice(quote: quote, now: later, maxAgeSeconds: 60, stream: reconnected) == nil)
    let before = StreamTimes(receivedAt: received, connectedAt: quote.receivedAt.date)
    #expect(LivePrice(quote: quote, now: later, maxAgeSeconds: 60, stream: before) != nil)
  }

  /// A quote of the shared GET /quotes fixture (ABCD: bid 12.50, ask 12.52).
  func fixtureQuote(_ symbol: String) throws -> LiveQuoteV1 {
    let response = try Wire.decoder().decode(QuotesResponseV1.self, from: fixture("quotes-response-v1.json"))
    return try #require(response.quotes.quotes.first { $0.symbol == symbol })
  }
}
