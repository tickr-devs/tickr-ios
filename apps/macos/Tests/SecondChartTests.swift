import Foundation
import Testing
@testable import TickrKit
@testable import TickrScreens

@MainActor
@Suite("The second of two charts on the Mac and iPad")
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
