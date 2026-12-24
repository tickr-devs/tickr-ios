import Foundation
import Testing
@testable import TickrKit
@testable import TickrScreens

/// Answers a replay's three reads from the contract's fixtures; anything else is refused.
private struct ReplayDayStub: APITransport {
  static let fixtures = ["/bars": "bars-v1.json", "/days/2026-11-16": "day-v1.json", "/events": "day-events-v1.json"]

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let known = Self.fixtures[url.path()]
    let body = try Data(contentsOf: fixturesDir.appending(path: known ?? "error-v1.json"))
    let response = try #require(HTTPURLResponse(url: url, statusCode: known == nil ? 503 : 200, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (body, response)
  }
}

@MainActor
@Suite("The Mac and iPad chart while a day is replayed")
struct ChartReplayTests {
  @Test("It draws the candles closed by the replay's minute, built anew for each minute; Done leaves none")
  func drawsTheMinute() async throws {
    let chart = ChartModel()
    let client = APIClient(baseURL: try #require(URL(string: "http://replay.test")), transport: ReplayDayStub())
    #expect(chart.replayPlot(timeframe: .m1) == nil)
    await chart.replay.open("ABCD", day: try WireDate("2026-11-16"), from: client)
    let whole = try #require(chart.replayPlot(timeframe: .m1))
    #expect(whole.candles.count == chart.replay.frame?.bars.count && whole.slots == chart.replay.slots(.m1))
    #expect(chart.replayPlot(timeframe: .m1)?.revision == whole.revision)
    chart.replay.player?.step(-1)
    let earlier = try #require(chart.replayPlot(timeframe: .m1))
    #expect(earlier.candles.count == whole.candles.count - 1 && earlier.slots == whole.slots)
    #expect(earlier.revision != whole.revision)
    chart.replay.close()
    #expect(chart.replayPlot(timeframe: .m1) == nil)
  }
}
