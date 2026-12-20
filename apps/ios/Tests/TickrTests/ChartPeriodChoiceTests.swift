import Foundation
import Synchronization
import Testing
@testable import Tickr
import TickrKit

/// Answers every request with the status and body set in `answer` (GET /chart for these tests).
struct ChartReadStub: APITransport {
  static let answer = Mutex((status: okStatus, body: Data()))
  static let okStatus = 200
  static let unavailable = 503

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let (status, body) = Self.answer.withLock { ($0.status, $0.body) }
    let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (body, response)
  }
}

/// The Chart tab's period row: a period reads its own range and interval, a change drops what
/// was read for the period before, and the minutes chosen last stay for the minutes chip.
@MainActor
@Suite(.container, .serialized) struct ChartPeriodChoiceTests {
  static let address = URL(string: "http://chart.test")!
  static let symbol = "ABCD"

  init() {
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: ChartReadStub())
    }
  }

  func answer(_ status: Int, _ fixture: String) throws {
    let body = try Data(contentsOf: fixturesDir.appending(path: fixture))
    ChartReadStub.answer.withLock { $0 = (status, body) }
  }

  /// A model showing `symbol` that has read `period` with the stub's answer.
  func chart(after period: ChartPeriod) async -> ChartModel {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.choose(period: period)
    await chart.loadRange(Self.address)
    return chart
  }

  @Test("Week's failed read is not shown as Month's")
  func failureStaysWithItsPeriod() async throws {
    try answer(ChartReadStub.unavailable, "error-v1.json")
    let chart = await chart(after: .week)
    #expect(chart.rangeFailure != nil)
    chart.choose(period: .month)
    #expect(chart.range == .fiveYears && chart.timeframe == .mo1)
    #expect(chart.rangeFailure == nil, "Month showed Week's failure")
  }

  @Test("Week's candles are not drawn as Month's")
  func candlesStayWithTheirPeriod() async throws {
    try answer(ChartReadStub.okStatus, "chart-v1.json")
    let chart = await chart(after: .week)
    #expect(chart.rangeChart != nil)
    chart.choose(period: .month)
    #expect(chart.rangeChart == nil, "Month kept Week's candles")
  }

  @Test("The minutes chosen last stay through the longer periods")
  func minutesStay() {
    let chart = ChartModel()
    chart.choose(period: .minutes(.m1))
    chart.choose(period: .day)
    #expect(chart.minutes == .m1 && chart.period == .day)
    chart.choose(period: .minutes(.h1))
    #expect(chart.minutes == .h1 && chart.range == .oneDay && chart.timeframe == .h1)
  }
}
