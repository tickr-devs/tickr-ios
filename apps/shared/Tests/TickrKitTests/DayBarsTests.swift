import FactoryTesting
import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// Answers GET /chart and GET /bars with a status and body each, and records the paths asked.
final class DayRoutes: URLProtocol {
  struct State: Sendable {
    var answers: [String: (Int, Data)] = [:]
    /// Extra response headers by path.
    var headers: [String: [String: String]] = [:]
    var asked: [String] = []
  }

  static let state = Mutex(State())

  static func session() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [DayRoutes.self]
    return URLSession(configuration: configuration)
  }

  override static func canInit(with request: URLRequest) -> Bool { true }
  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url else { return }
    let path = url.path()
    let answer = Self.state.withLock { state in
      state.asked.append(path)
      return (state.answers[path] ?? (404, Data()), state.headers[path] ?? [:])
    }
    let fields = answer.1.merging(["Content-Type": "application/json"]) { ours, _ in ours }
    if let response = HTTPURLResponse(url: url, statusCode: answer.0.0, httpVersion: "HTTP/1.1",
      headerFields: fields) {
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    }
    client?.urlProtocol(self, didLoad: answer.0.1)
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}

@Suite(.container, .serialized) struct DayBarsTests {
  let client: APIClient
  /// The day of the fixtures (chart-v1 and bars-v1).
  let day = try? WireDate("2026-11-16")

  init() throws {
    client = APIClient(baseURL: try #require(URL(string: "http://127.0.0.1:8766")), transport: DayRoutes.session())
    let chart = try fixture("chart-v1.json")
    let bars = try fixture("bars-v1.json")
    DayRoutes.state.withLock {
      $0 = DayRoutes.State(answers: ["/chart": (200, chart), "/bars": (200, bars)], asked: [])
    }
  }

  @Test("Today is read from market data, every screen alike")
  func todayFromMarketData() async throws {
    let day = try #require(day)
    let read = try await DayBars.read(client, symbol: "ABCD", day: day, today: day)
    guard case .marketData(let chart) = read else {
      Issue.record("today was not read from market data")
      return
    }
    #expect(read.bars.map(\.close) == chart.bars.map(\.close))
    #expect(DayRoutes.state.withLock { $0.asked } == ["/chart"])
  }

  @Test("A recorded day is the bot's capture; market data is not asked")
  func recordedDayFromCapture() async throws {
    let day = try #require(day)
    let read = try await DayBars.read(client, symbol: "ABCD", day: day, today: try WireDate("2026-11-17"))
    guard case .capture = read else {
      Issue.record("a recorded day did not read the capture")
      return
    }
    #expect(DayRoutes.state.withLock { $0.asked } == ["/bars"])
  }

  @Test("Today without market data (503), or before its session began, is the capture")
  func todayWithoutMarketData() async throws {
    let day = try #require(day)
    let off = Data(#"{"error": "unavailable", "cause": "chart market data is off", "api_version": 1}"#.utf8)
    DayRoutes.state.withLock { $0.answers["/chart"] = (503, off) }
    guard case .capture = try await DayBars.read(client, symbol: "ABCD", day: day, today: day) else {
      Issue.record("a 503 did not fall back to the capture")
      return
    }
    // The latest session is still the day before (before 04:00): its candles are not today's.
    // A fresh wait, so the chart is asked again at once (`MarketDataWait`).
    Container.shared.marketDataWait.register { MarketDataWait() }
    let tomorrow = try WireDate("2026-11-17")
    DayRoutes.state.withLock { $0.answers["/chart"] = (200, (try? fixture("chart-v1.json")) ?? Data()) }
    guard case .capture = try await DayBars.read(client, symbol: "ABCD", day: tomorrow, today: tomorrow) else {
      Issue.record("yesterday's session was taken for today")
      return
    }
  }

  @Test("A spent chart budget (429) is the capture, with or without Retry-After")
  func spentBudgetIsTheCapture() async throws {
    let day = try #require(day)
    let limited = Data(#"{"error": "rate_limited", "cause": "chart read budget", "api_version": 1}"#.utf8)
    DayRoutes.state.withLock { $0.answers["/chart"] = (429, limited) }
    guard case .capture = try await DayBars.read(client, symbol: "ABCD", day: day, today: day) else {
      Issue.record("a 429 without Retry-After did not fall back to the capture")
      return
    }
    // With Retry-After the refusal is `APIError.limited`; a fresh wait, so the chart is asked.
    Container.shared.marketDataWait.register { MarketDataWait() }
    DayRoutes.state.withLock { $0.headers["/chart"] = ["Retry-After": "12"]; $0.asked = [] }
    guard case .capture = try await DayBars.read(client, symbol: "ABCD", day: day, today: day) else {
      Issue.record("a 429 with Retry-After did not fall back to the capture")
      return
    }
    #expect(DayRoutes.state.withLock { $0.asked } == ["/chart", "/bars"])
  }

  @Test("Any other refusal is an error, never a silent switch of source")
  func otherRefusalsFail() async throws {
    let day = try #require(day)
    let broken = Data(#"{"error": "internal", "cause": "chart failed", "api_version": 1}"#.utf8)
    DayRoutes.state.withLock { $0.answers["/chart"] = (500, broken) }
    await #expect(throws: APIError.self) {
      try await DayBars.read(client, symbol: "ABCD", day: day, today: day)
    }
  }

  @Test("A market-data answer with no candle of the day yet: every reader gets the capture")
  func emptyAnswer() async throws {
    let day = try #require(day)
    var empty = try #require(try JSONSerialization.jsonObject(with: fixture("chart-v1.json")) as? [String: Any])
    empty["bars"] = [Any]()
    let data = try JSONSerialization.data(withJSONObject: empty)
    DayRoutes.state.withLock { $0.answers["/chart"] = (200, data) }
    guard case .capture(let captured) = try await DayBars.read(client, symbol: "ABCD", day: day, today: day) else {
      Issue.record("an empty market-data answer was shown instead of the capture")
      return
    }
    #expect(!captured.bars.isEmpty)
    #expect(DayRoutes.state.withLock { $0.asked } == ["/chart", "/bars"])
  }

  @Test("After a 503 every screen reads the capture without asking market data again until the wait ends")
  func aRefusalHoldsTheChart() async throws {
    let day = try #require(day)
    let clock = TestClock()
    Container.shared.now.register { { clock.now } }
    let off = Data(#"{"error": "unavailable", "cause": "chart market data is off", "api_version": 1}"#.utf8)
    DayRoutes.state.withLock { $0.answers["/chart"] = (503, off) }
    for _ in 0..<3 {
      guard case .capture = try await DayBars.read(client, symbol: "ABCD", day: day, today: day) else {
        Issue.record("a held chart did not fall back to the capture")
        return
      }
    }
    #expect(DayRoutes.state.withLock { $0.asked } == ["/chart", "/bars", "/bars", "/bars"])
    // The wait over, market data is asked again; its answer ends the hold.
    clock.advance(MarketDataWait.firstWait)
    DayRoutes.state.withLock { $0.answers["/chart"] = (200, (try? fixture("chart-v1.json")) ?? Data()); $0.asked = [] }
    guard case .marketData = try await DayBars.read(client, symbol: "ABCD", day: day, today: day) else {
      Issue.record("market data was not asked again after the wait")
      return
    }
    #expect(DayRoutes.state.withLock { $0.asked } == ["/chart"])
  }
}
