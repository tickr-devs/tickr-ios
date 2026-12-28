import FactoryTesting
import Foundation
import Synchronization
import Testing
@testable import TickrKit
@testable import TickrScreens

/// Answers GET /bars from the contract's fixture, with no bars when `empty`, while the link is up;
/// every other read fails.
private final class CutLink: APITransport {
  let cut = Mutex(false)
  let empty = Mutex(false)

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    guard let url = request.url, url.path() == "/bars", !cut.withLock({ $0 }) else { throw URLError(.timedOut) }
    var body = try Data(contentsOf: fixturesDir.appending(path: "bars-v1.json"))
    if empty.withLock({ $0 }) {
      var answer = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
      answer["bars"] = [Any]()
      body = try JSONSerialization.data(withJSONObject: answer)
    }
    let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (body, response)
  }
}

@MainActor
@Suite("The Mac and iPad chart when its screen comes back", .container)
struct ChartReturnTests {
  private let link = CutLink()

  init() {
    Container.shared.apiClient.register { [link] in APIClient(baseURL: $0.baseURL, transport: link) }
  }

  private func reading(
    _ bot: String = "http://bot.test", symbol: String = "ABCD", day: String = "2026-11-16", live: Bool = false,
    range: ChartRange = .oneDay, interval: Timeframe = .m1
  ) throws -> ChartReading {
    ChartReading(endpoint: APIClient.Endpoint(baseURL: try #require(URL(string: bot))), symbol: symbol,
      day: try WireDate(day), live: live, range: range, interval: interval)
  }

  /// What the screen does with `reading` each time it comes: whether it started with no candles.
  private func visit(_ chart: ChartModel, _ reading: ChartReading) async -> Bool {
    let anew = chart.begin(reading)
    await chart.keepReading(reading)
    return anew
  }

  @Test("The same reading keeps its candles and their window while the read fails, and reads again once the link is back")
  func keepsTheCandles() async throws {
    let chart = ChartModel(), reading = try reading()
    #expect(await visit(chart, reading))
    let drawn = try #require(chart.plot(timeframe: .m1))
    let window = Viewport(visible: 40)
    chart.viewport = window
    link.cut.withLock { $0 = true }
    #expect(await !visit(chart, reading))
    #expect(chart.error != nil && chart.holds("ABCD"))
    #expect(chart.plot(timeframe: .m1)?.revision == drawn.revision)
    link.cut.withLock { $0 = false }
    #expect(await !visit(chart, reading))
    #expect(chart.error == nil && chart.plot(timeframe: .m1) != nil && chart.viewport == window)
  }

  @Test("Another bot, symbol, day, range or interval forgets the candles and their window")
  func anotherReading() async throws {
    let others = [
      try reading("http://other.test"), try reading(symbol: "WXYZ"), try reading(day: "2026-11-13"),
      try reading(live: true), try reading(range: .fiveDays), try reading(interval: .m5),
    ]
    for other in others {
      let chart = ChartModel()
      _ = await visit(chart, try reading())
      try #require(chart.bars != nil)
      chart.viewport = Viewport(visible: 40)
      #expect(chart.begin(other) && chart.bars == nil && chart.viewport == Viewport.opening)
    }
  }

  @Test("With no candles yet, never read or none answered, a failure is forgotten: the chart says it loads",
    arguments: [false, true])
  func nothingToKeep(answered: Bool) async throws {
    let chart = ChartModel(), reading = try reading()
    if answered {
      link.empty.withLock { $0 = true }
      _ = await visit(chart, reading)
      try #require(chart.bars?.bars.isEmpty == true && chart.error == nil)
    }
    link.cut.withLock { $0 = true }
    _ = await visit(chart, reading)
    try #require(chart.error != nil)
    #expect(chart.begin(reading) && chart.error == nil)
  }
}
