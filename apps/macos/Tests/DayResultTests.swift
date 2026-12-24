import Foundation
import Synchronization
import Testing
import TickrKit
@testable import TickrScreens

/// Today's result in its two parts, which the Overview's ring and both Risk cards show.
extension AppModelTests {
  /// Today's market data with its last bar still current for the status fixture's bot (15:00:02 UTC).
  static func currentChart() throws -> Data {
    var chart = try #require(JSONSerialization.jsonObject(with: try todayChart()) as? [String: Any])
    var bars = try #require(chart["bars"] as? [[String: Any]])
    bars[bars.count - 1]["start"] = "2026-11-16T14:59:00.000Z"
    chart["bars"] = bars
    return try JSONSerialization.data(withJSONObject: chart)
  }

  @Test("The day's result waits for every open position's price, then counts each on top of the closed trades")
  func todayResultParts() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(model.todayResultParts == nil && model.todayWaitingParts == nil)
    RouteProtocol.routes.withLock { $0.failing = ["/chart"] }
    await model.refreshStatus()
    let closed = try #require(model.status?.resultTodayUsd.value)
    #expect(model.todayResultParts == nil)
    // Its lines are laid out meanwhile: the closed part as read, an open part standing in.
    #expect(model.todayWaitingParts?.closed == closed && model.todayWaitingParts?.open != 0)

    let chart = try Self.currentChart()
    RouteProtocol.routes.withLock { $0.failing = []; $0.bodies["/chart"] = chart }
    await model.refreshPositionBars()
    let open = try model.positions.map { try #require($0.unrealized) }.reduce(0, +)
    #expect(open != 0)
    #expect(model.todayResultParts == Board.DayParts(closed: closed, open: open))
    #expect(model.todayTotal == closed + open)
  }

  @Test("With nothing open no open part stands in, so the line of parts has nothing to add")
  func noOpenPartWaiting() async throws {
    var response = try #require(JSONSerialization.jsonObject(with: try Self.twoPositionStatus()) as? [String: Any])
    var status = try #require(response["status"] as? [String: Any])
    status["positions"] = [[String: Any]]()
    status["position"] = NSNull()
    response["status"] = status
    let flat = try JSONSerialization.data(withJSONObject: response)
    RouteProtocol.routes.withLock { $0.bodies["/status"] = flat }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    let closed = try #require(model.status?.resultTodayUsd.value)
    #expect(model.todayWaitingParts == Board.DayParts(closed: closed, open: 0))
    #expect(model.todayResultParts == Board.DayParts(closed: closed, open: 0))
  }
}
