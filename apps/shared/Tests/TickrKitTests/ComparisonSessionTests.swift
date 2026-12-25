import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// Answers GET /chart and /bars from the contract's fixtures and keeps what was asked.
private final class CandleRoutes: APITransport {
  let asked = Mutex<[String]>([])

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    asked.withLock { $0.append(url.path()) }
    let response = try #require(HTTPURLResponse(
      url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]))
    return (try fixture(url.path() == "/chart" ? "chart-v1.json" : "bars-v1.json"), response)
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
}
