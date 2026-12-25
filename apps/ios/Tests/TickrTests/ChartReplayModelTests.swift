import Foundation
import Testing
@testable import Tickr
import TickrKit

/// Answers the chart's and the replay's reads from the contract's fixtures; anything else is refused.
private struct ReplayDayStub: APITransport {
  static let fixtures = [
    "/bars": "bars-v1.json", "/days/2026-11-16": "day-v1.json", "/days": "days-v1.json", "/events": "day-events-v1.json",
  ]

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let fixture = Self.fixtures[url.path()]
    let body = try Data(contentsOf: fixturesDir.appending(path: fixture ?? "error-v1.json"))
    let status = fixture == nil ? ChartAnswers.unavailable : ChartAnswers.okStatus
    let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (body, response)
  }
}

/// The Chart tab while a day is replayed: it draws the replay's minute and nothing live, and Done
/// brings the period back.
@MainActor
@Suite(.container, .serialized) struct ChartReplayModelTests {
  static let address = URL(string: "http://chart.test")!
  static let symbol = "ABCD"

  init() {
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: ReplayDayStub())
    }
  }

  @Test("A replay draws its minute; Done brings the chosen period back")
  func opensAndEnds() async throws {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.choose(period: .week)
    await chart.playDay(try WireDate("2026-11-16"), from: Self.address)
    #expect(chart.replay.isOpen && chart.period?.isMinutes == true)
    let shown = try #require(chart.replay.frame?.bars)
    let candles = chart.series?.candles.count
    #expect(candles == ChartSeries(bars: shown, timeframe: chart.timeframe).candles.count)
    #expect(chart.replaySlots != nil && chart.quote == nil && !chart.isToday && !chart.takesLiveMinutes)
    await chart.endReplay(nil)
    #expect(!chart.replay.isOpen && chart.period == .week && chart.replaySlots == nil && chart.holding == nil)
  }

  @Test("Another symbol goes on with the same day")
  func symbolKeepsTheDay() async throws {
    let day = try WireDate("2026-11-16")
    let chart = ChartModel()
    chart.symbol = Self.symbol
    await chart.playDay(day, from: Self.address)
    await chart.show(symbol: "WXYZ", from: Self.address)
    #expect(chart.replay.day == day && chart.replay.symbol == "WXYZ")
  }

  @Test("Opening the replay closes the drawing tool; the drawings stay with the symbol")
  func oneToolAtATime() async throws {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.drawings.open()
    #expect(chart.drawings.isOpen && chart.drawings.symbol == Self.symbol)
    await chart.playDay(try WireDate("2026-11-16"), from: Self.address)
    #expect(!chart.drawings.isOpen && chart.drawings.symbol == Self.symbol)
  }

  @Test("The second chart stands on the first one's day with its own minutes; the replay closes it")
  func secondChart() async throws {
    let chart = ChartModel()
    await chart.load(Self.address, preferring: Self.symbol)
    chart.openSecond()
    let second = try #require(chart.second)
    #expect(second.period?.isMinutes == true && second.period != chart.period)
    await second.stand(beside: chart, from: Self.address)
    #expect(second.symbol == chart.symbol && second.selectedDay == chart.selectedDay && second.drawnSeries != nil)
    #expect(second.phase == chart.phase)
    await chart.playDay(try WireDate("2026-11-16"), from: Self.address)
    #expect(chart.second == nil)
  }

  @Test("Opening the second chart closes the drawing tool")
  func secondChartClosesDrawing() {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.drawings.open()
    chart.openSecond()
    #expect(chart.second != nil && !chart.drawings.isOpen)
  }
}
