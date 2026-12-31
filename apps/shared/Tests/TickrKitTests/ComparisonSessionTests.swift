import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// Answers GET /chart and /bars from the contract's fixtures and keeps what was asked.
private final class CandleRoutes: APITransport {
  let asked = Mutex<[String]>([])
  let fails = Mutex(false)
  /// Market data answers without today's candles, so the read falls back to the capture.
  let marketDataGone = Mutex(false)
  private let nothingRecorded: Bool

  private static let noCandles = Data(#"""
    {"symbol": "WXYZ", "interval": "5m", "range": "1d", "source": "massive", "cached_at": null, "cause": null,
     "bars": [], "before": null, "next_before": null, "api_version": 1}
    """#.utf8)

  init(nothingRecorded: Bool = false) { self.nothingRecorded = nothingRecorded }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    asked.withLock { $0.append(url.path()) }
    if fails.withLock({ $0 }) { throw URLError(.cannotConnectToHost) }
    let recorded = nothingRecorded
      ? Data(#"{"environment": "sandbox", "symbol": "WXYZ", "day": "2026-11-16", "api_version": 1, "bars": []}"#.utf8)
      : try fixture("bars-v1.json")
    let response = try #require(HTTPURLResponse(
      url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]))
    guard url.path() == "/chart" else { return (recorded, response) }
    return (marketDataGone.withLock { $0 } ? Self.noCandles : try fixture("chart-v1.json"), response)
  }
}

@MainActor
@Suite("Symbols compared with the chart's own")
struct ComparisonSessionTests {
  let session = ComparisonSession()
  let day: WireDate
  let endpoint: APIClient.Endpoint

  init() throws {
    day = try WireDate("2026-11-16")
    endpoint = APIClient.Endpoint(baseURL: try #require(URL(string: "http://compare.test")))
  }

  private func reading(_ symbol: String, live: Bool) -> ComparisonSession.Reading? {
    session.reading(beside: symbol, ComparisonSession.Reading(
      endpoint: endpoint, day: day, live: live, interval: .m5, range: .oneDay, first: nil))
  }

  @Test("A symbol keeps its colour while others come and go; four at most")
  func places() {
    for symbol in ["AA", "BB", "CC", "DD", "EE"] { session.toggle(symbol) }
    #expect(session.picks.map(\.symbol) == ["AA", "BB", "CC", "DD"] && !session.hasRoom)
    session.toggle("BB")
    #expect(session.picks.map(\.place) == [0, 2, 3] && session.hasRoom)
    session.toggle("EE")
    #expect(session.picks.last == ComparisonSession.Pick(symbol: "EE", place: 1))
    session.close()
    #expect(!session.isOpen && reading("ABCD", live: false) == nil)
  }

  @Test("A compared symbol the chart turns to gives its place back; another symbol changes nothing")
  func shown() async throws {
    for symbol in ["AA", "BB", "CC", "DD"] { session.toggle(symbol) }
    let routes = CandleRoutes()
    routes.fails.withLock { $0 = true }
    await session.follow(reading("ABCD", live: false), from: APIClient(baseURL: endpoint.baseURL, transport: routes))
    #expect(session.failures.count == 4)
    session.show("ABCD")
    session.show(nil)
    #expect(session.picks.count == 4)
    session.show("BB")
    #expect(session.picks.map(\.symbol) == ["AA", "CC", "DD"] && session.hasRoom && session.failures["BB"] == nil)
    session.close()
    session.toggle("AA")
    session.show("AA")
    #expect(!session.isOpen)
  }

  @Test("A recorded day is read once from the bot's capture; the shown symbol itself is not compared")
  func recordedDay() async throws {
    let routes = CandleRoutes()
    session.toggle("WXYZ")
    #expect(reading("WXYZ", live: false) == nil && session.comparison("WXYZ", over: [], .m5) == nil)
    let captured = try Wire.decoder().decode(BarsV1.self, from: fixture("bars-v1.json"))
    let candles = ChartSeries(bars: captured.bars, timeframe: .m5).candles
    #expect(session.comparison("ABCD", over: candles, .m5)?.lines(candles.indices).first?.prices.contains { $0 != nil } == false)
    await session.follow(reading("ABCD", live: false), from: APIClient(baseURL: endpoint.baseURL, transport: routes))
    #expect(routes.asked.withLock { $0 } == ["/bars"])
    let line = try #require(session.comparison("ABCD", over: candles, .m5)?.lines(candles.indices).first)
    // The same candles under another name lie on the shown symbol's own closes.
    #expect(zip(line.prices, candles).allSatisfy { price, candle in price.map { abs($0 - candle.close) < 1e-9 } == true })
  }

  @Test("A symbol that cannot be read says why until it is read; a later failure keeps its candles")
  func failure() async throws {
    let routes = CandleRoutes(), client = APIClient(baseURL: endpoint.baseURL, transport: routes)
    session.toggle("WXYZ")
    routes.fails.withLock { $0 = true }
    await session.follow(reading("ABCD", live: false), from: client)
    #expect(session.failures.keys.sorted() == ["WXYZ"])
    routes.fails.withLock { $0 = false }
    await session.follow(reading("ABCD", live: false), from: client)
    #expect(session.failures.isEmpty)
    routes.fails.withLock { $0 = true }
    await session.follow(reading("ABCD", live: false), from: client)
    #expect(session.failures.isEmpty)
    session.toggle("WXYZ")
    session.toggle("WXYZ")
    await session.follow(reading("ABCD", live: false), from: client)
    #expect(session.failures.count == 1)
    session.close()
    #expect(session.failures.isEmpty)
  }

  @Test("A range is read page by page back to the chart's first candle, and again when the range changes")
  func pages() async throws {
    let routes = PagedRoutes(), client = APIClient(baseURL: endpoint.baseURL, transport: routes)
    session.toggle("WXYZ")
    func reading(_ range: ChartRange, first: String) throws -> ComparisonSession.Reading? {
      session.reading(beside: "ABCD", ComparisonSession.Reading(
        endpoint: endpoint, day: day, live: true, interval: .d1, range: range, first: try WireTime(first).date))
    }
    let candles = [PagedRoutes.older, PagedRoutes.newest].compactMap { try? WireTime($0).date }.map { start in
      Candle(start: start, end: start.addingTimeInterval(86_400), open: 5, high: 5, low: 5, close: 5, volume: 1)
    }
    func prices() -> [Double?]? { session.comparison("ABCD", over: candles, .d1)?.lines(candles.indices).first?.prices }
    await session.follow(try reading(.oneYear, first: PagedRoutes.newest), from: client)
    #expect(routes.asked.withLock { $0 } == [nil] && prices() == [nil, 5])
    await session.follow(try reading(.oneYear, first: PagedRoutes.older), from: client)
    #expect(routes.asked.withLock { $0 } == [nil, nil, PagedRoutes.before] && prices() == [5, 10])
    // A read that fails later keeps the candles.
    routes.fails.withLock { $0 = .everything }
    await session.follow(try reading(.oneYear, first: PagedRoutes.older), from: client)
    #expect(prices() == [5, 10] && session.failures.isEmpty)
    // Candles of another range are never shown for this one.
    await session.follow(try reading(.threeMonths, first: PagedRoutes.older), from: client)
    #expect(prices() == [nil, nil] && session.failures.count == 1)
  }

  @Test("An older page that fails leaves the newer candles; the next read asks for it again")
  func olderPageFails() async throws {
    let routes = PagedRoutes(), client = APIClient(baseURL: endpoint.baseURL, transport: routes)
    session.toggle("WXYZ")
    let newest = try WireTime(PagedRoutes.newest).date
    let candles = [Candle(start: newest, end: newest.addingTimeInterval(86_400), open: 5, high: 5, low: 5, close: 5, volume: 1)]
    let reading = session.reading(beside: "ABCD", ComparisonSession.Reading(
      endpoint: endpoint, day: day, live: true, interval: .d1, range: .oneYear, first: try WireTime(PagedRoutes.older).date))
    routes.fails.withLock { $0 = .olderPages }
    await session.follow(reading, from: client)
    #expect(session.comparison("ABCD", over: candles, .d1)?.lines(candles.indices).first?.prices == [5])
    #expect(session.failures.isEmpty)
    routes.fails.withLock { $0 = .nothing }
    await session.follow(reading, from: client)
    #expect(routes.asked.withLock { $0 } == [nil, PagedRoutes.before, nil, PagedRoutes.before])
  }

  @Test("A recorded day's range ends on that day")
  func recordedRange() async throws {
    let routes = PagedRoutes()
    session.toggle("WXYZ")
    let reading = session.reading(beside: "ABCD", ComparisonSession.Reading(
      endpoint: endpoint, day: day, live: false, interval: .d1, range: .oneYear, first: nil))
    await session.follow(reading, from: APIClient(baseURL: endpoint.baseURL, transport: routes))
    #expect(routes.asked.withLock { $0 } == ["2026-11-17"])
  }

  @Test("Today is read from market data, again and again until the chart leaves")
  func today() async throws {
    let routes = CandleRoutes(), session = ComparisonSession(reload: .milliseconds(1))
    session.toggle("WXYZ")
    let reading = session.reading(beside: "ABCD", ComparisonSession.Reading(
      endpoint: endpoint, day: day, live: true, interval: .m5, range: .oneDay, first: nil))
    let client = APIClient(baseURL: endpoint.baseURL, transport: routes)
    let follows = Task { await session.follow(reading, from: client) }
    while routes.asked.withLock({ $0.count }) < 3 { try await Task.sleep(for: .milliseconds(1)) }
    follows.cancel()
    await follows.value
    #expect(routes.asked.withLock { Set($0) } == ["/chart"])
    let chart = try Wire.decoder().decode(ChartV1.self, from: fixture("chart-v1.json"))
    let candles = Candles.chart(chart.bars, interval: .m5)
    let line = try #require(session.comparison("ABCD", over: candles, .m5)?.lines(candles.indices).first)
    #expect(zip(line.prices, candles).allSatisfy { price, candle in price.map { abs($0 - candle.close) < 1e-9 } == true })
  }

  @Test("Today's candles stay while market data has none and the bot recorded none")
  func todayFallsBack() async throws {
    let routes = CandleRoutes(nothingRecorded: true), session = ComparisonSession(reload: .milliseconds(1))
    session.toggle("WXYZ")
    let reading = session.reading(beside: "ABCD", ComparisonSession.Reading(
      endpoint: endpoint, day: day, live: true, interval: .m5, range: .oneDay, first: nil))
    let client = APIClient(baseURL: endpoint.baseURL, transport: routes)
    let follows = Task { await session.follow(reading, from: client) }
    while routes.asked.withLock({ $0.count }) < 2 { try await Task.sleep(for: .milliseconds(1)) }
    routes.marketDataGone.withLock { $0 = true }
    // The second fallback begins only after the first one was kept.
    while routes.asked.withLock({ $0.count { $0 == "/bars" } }) < 2 { try await Task.sleep(for: .milliseconds(1)) }
    follows.cancel()
    await follows.value
    let candles = Candles.chart(try Wire.decoder().decode(ChartV1.self, from: fixture("chart-v1.json")).bars, interval: .m5)
    let line = try #require(session.comparison("ABCD", over: candles, .m5)?.lines(candles.indices).first)
    #expect(line.prices.allSatisfy { $0 != nil } && session.failures.isEmpty)
  }

  @Test("A day without recorded candles says so")
  func nothingRecorded() async {
    let routes = CandleRoutes(nothingRecorded: true)
    session.toggle("WXYZ")
    await session.follow(reading("ABCD", live: false), from: APIClient(baseURL: endpoint.baseURL, transport: routes))
    #expect(session.failures["WXYZ"] == String(localized: ComparisonWords.notRecorded))
  }

  @Test("Market data without candles gives its cause, or says so without one")
  func empty() async throws {
    let routes = PagedRoutes(cause: "symbol not covered"), silent = PagedRoutes(empty: true)
    session.toggle("WXYZ")
    let reading = session.reading(beside: "ABCD", ComparisonSession.Reading(
      endpoint: endpoint, day: day, live: true, interval: .d1, range: .oneYear, first: nil))
    await session.follow(reading, from: APIClient(baseURL: endpoint.baseURL, transport: routes))
    #expect(session.failures["WXYZ"]?.contains("symbol not covered") == true)
    await session.follow(reading, from: APIClient(baseURL: endpoint.baseURL, transport: silent))
    #expect(session.failures["WXYZ"] == String(localized: ComparisonWords.noCandles))
  }
}

/// Two pages of daily candles, the older one asked by `before`; or none, with a cause.
private final class PagedRoutes: APITransport {
  static let older = "2025-01-02T05:00:00.000Z"
  static let newest = "2025-01-06T05:00:00.000Z"
  static let before = "2025-01-06"

  enum Failing { case nothing, olderPages, everything }

  /// The `before` of every read, in order.
  let asked = Mutex<[String?]>([])
  let fails = Mutex(Failing.nothing)
  private let cause: String?
  private let empty: Bool

  /// No candles with a `cause`, or `empty` without one.
  init(cause: String? = nil, empty: Bool = false) {
    self.cause = cause
    self.empty = empty || cause != nil
  }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    let before = query.first { $0.name == "before" }?.value
    asked.withLock { $0.append(before) }
    let failing = fails.withLock { $0 }
    if failing == .everything || failing == .olderPages && before != nil { throw URLError(.cannotConnectToHost) }
    let range = query.first { $0.name == "range" }?.value ?? ""
    let start = before == nil ? Self.newest : Self.older, close = before == nil ? 20 : 10
    let bar = """
      {"start": "\(start)", "open": "\(close)", "high": "\(close)", "low": "\(close)", "close": "\(close)",
       "volume": "100", "extended": false}
      """
    let json = """
      {"symbol": "WXYZ", "interval": "1d", "range": "\(range)", "source": "massive", "cached_at": null,
       "cause": \(cause.map { "\"\($0)\"" } ?? "null"), "bars": [\(empty ? "" : bar)],
       "before": \(before.map { "\"\($0)\"" } ?? "null"),
       "next_before": \(before == nil && !empty ? "\"\(Self.before)\"" : "null"), "api_version": 1}
      """
    let response = try #require(HTTPURLResponse(
      url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]))
    return (Data(json.utf8), response)
  }
}
