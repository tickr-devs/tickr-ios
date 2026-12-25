import FactoryTesting
import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// Answers GET /chart and GET /chart/live with their fixtures and records each route asked
/// (path and query).
final class ChartRoutes: URLProtocol {
  static let asked = Mutex<[String]>([])
  static let answers = Mutex<[String: Data]>([:])

  static func session() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [ChartRoutes.self]
    return URLSession(configuration: configuration)
  }

  override static func canInit(with request: URLRequest) -> Bool { true }
  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url else { return }
    Self.asked.withLock { $0.append(LiveSocket.route(of: url)) }
    let body = Self.answers.withLock { $0[url.path()] }
    let status = body == nil ? 404 : 200
    if let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]) {
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    }
    client?.urlProtocol(self, didLoad: body ?? Data())
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}

@Suite(.container, .serialized) struct ChartRequestTests {
  let client: APIClient

  init() throws {
    client = APIClient(baseURL: try #require(URL(string: "http://127.0.0.1:8767")), transport: ChartRoutes.session())
    let chart = try fixture("chart-v1.json")
    let live = try fixture("chart-live-response-v1.json")
    ChartRoutes.answers.withLock { $0 = ["/chart": chart, "/chart/live": live] }
    ChartRoutes.asked.withLock { $0 = [] }
  }

  @Test("The read of the live minutes asks the route its socket watch follows, and decodes")
  func liveRead() async throws {
    let answer = try await client.chartLive(symbol: "ABCD")
    #expect(ChartRoutes.asked.withLock { $0 } == [client.chartLiveWatch(symbol: "ABCD").path])
    #expect(answer.symbol == (try Wire.decoder().decode(
      ChartLiveResponseV1.self, from: fixture("chart-live-response-v1.json")).symbol))
  }

  @Test("An older page sends its before date; the newest page sends none")
  func beforeQuery() async throws {
    _ = try await client.chart(symbol: "ABCD", interval: .m5, range: .oneDay)
    _ = try await client.chart(symbol: "ABCD", interval: .m5, range: .oneDay, before: try WireDate("2026-11-16"))
    #expect(ChartRoutes.asked.withLock { $0 } == [
      "/chart?symbol=ABCD&interval=5m&range=1d",
      "/chart?symbol=ABCD&interval=5m&range=1d&before=2026-11-16",
    ])
  }

  @Test("A range through a recorded day asks for the page that ends on it; through no day, the latest")
  func throughADay() async throws {
    _ = try await client.chart(symbol: "ABCD", interval: .mo1, range: .fiveYears, through: try WireDate("2026-11-30"))
    _ = try await client.chart(symbol: "ABCD", interval: .mo1, range: .fiveYears, through: nil)
    #expect(ChartRoutes.asked.withLock { $0 } == [
      "/chart?symbol=ABCD&interval=1mo&range=5y&before=2026-12-01",
      "/chart?symbol=ABCD&interval=1mo&range=5y",
    ])
  }
}
