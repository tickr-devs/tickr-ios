import FactoryTesting
import Foundation
import Testing
@testable import TickrKit
@testable import TickrScreens

@MainActor
@Suite("The second of two charts on the Mac and iPad", .container)
struct SecondChartTests {
  private func second() -> SecondChart { SecondChart(chart: ChartModel(liveOwner: ChartModel.secondLiveOwner)) }

  @Test("It opens on the first chart's symbol in five-minute candles, or one-minute ones beside five")
  func opensInOtherMinutes() {
    let second = second()
    second.open("ABCD", beside: .minutes(.m1))
    #expect(second.isOpen && !second.isActive && second.symbol == "ABCD" && second.period == .minutes(.m5))
    second.close()
    second.open("KLMN", beside: .minutes(.m5))
    #expect(second.symbol == "KLMN" && second.period == .minutes(.m1))
  }

  @Test("Another symbol or period opens on the whole range; a longer period keeps the minutes chosen last")
  func opensAnew() {
    let second = second()
    second.open("ABCD", beside: .minutes(.m1))
    second.viewport = Viewport(visible: 40)
    second.choose(.minutes(.m5))
    #expect(second.viewport != Viewport.opening)
    second.choose(.day)
    #expect(second.viewport == Viewport.opening && second.minutes == .m5)
    second.viewport = Viewport(visible: 40)
    second.symbol = "KLMN"
    #expect(second.viewport == Viewport.opening)
  }

  @Test("On the screen it shows its own symbol's drawings; closed, it forgets them, to read them anew")
  func drawings() async throws {
    let demo = DemoChart(), second = Container.shared.secondChart()
    demo.start()
    defer {
      second.close()
      demo.stop()
    }
    let window = try await demo.open()
    let first = try #require(demo.chart.drawings.symbol)
    let other = try #require(demo.model.todayDocument?.barSymbols.first { $0 != first })
    second.open(other, beside: nil)
    for _ in 0..<DemoChart.polls where second.chart.drawings.symbol != other { try await Task.sleep(for: DemoChart.poll) }
    #expect(second.chart.drawings.symbol == other && demo.chart.drawings.symbol == first)
    second.close()
    #expect(second.chart.drawings.symbol == nil)
    demo.close(window)
  }

  @Test("Closed, it draws nothing and is no longer the active one")
  func closes() throws {
    let second = second()
    second.open("ABCD", beside: nil)
    second.isActive = true
    second.close()
    #expect(!second.isOpen && !second.isActive)
    let endpoint = APIClient.Endpoint(baseURL: try #require(URL(string: "http://second.test")))
    let reading = ChartReading(endpoint: endpoint, symbol: "ABCD", day: try WireDate("2026-11-16"), live: false,
      range: .oneDay, interval: .m5)
    #expect(second.plot(reading, today: nil) == nil)
  }
}
