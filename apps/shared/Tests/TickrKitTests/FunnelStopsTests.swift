import Foundation
import Testing
@testable import TickrKit

/// The funnel's stop line: the open positions' stops by kind, a problem's first, and the headline.
@Suite struct FunnelStopsTests {
  func headline(_ stops: FunnelStops) -> String { String(localized: stops.headline) }

  @Test("No buy, no line")
  func none() {
    #expect(FunnelStops([], bought: 0) == nil)
    #expect(FunnelStops([], bought: nil) == nil)
  }

  @Test("Every trade closed: bought, none open, no chip and no word of protection")
  func noneOpen() throws {
    let stops = try #require(FunnelStops([], bought: 8))
    #expect(stops.chips.isEmpty && stops.problem == nil)
    #expect(headline(stops) == "8 bought · none open now")
  }

  @Test("The lines one position can have: the same buys, its stop of every kind")
  func withOneOpen() throws {
    let flat = try #require(FunnelStops([], bought: 8))
    #expect(flat.withOneOpen == FunnelStops.Kind.allCases.compactMap { FunnelStops([$0], bought: 8) })
    #expect(flat.withOneOpen.count == FunnelStops.Kind.allCases.count)
  }

  @Test("Only the open positions' stops are counted")
  func open() throws {
    let stops = try #require(FunnelStops([.broker], bought: 11))
    #expect(stops.chips == [.init(kind: .broker, count: 1)])
    #expect(headline(stops) == "11 bought · 1 open, protected")
    let both = try #require(FunnelStops([.broker, .bot, .broker], bought: 11))
    #expect(both.chips == [.init(kind: .broker, count: 2), .init(kind: .bot, count: 1)])
    #expect(headline(both) == "11 bought · 3 open, protected")
  }

  @Test("The worst problem takes the headline, counted against the open positions", arguments: [
    ([FunnelStops.Kind.broker, .refused, .broker], "1 of 3 stops refused by the broker"),
    ([FunnelStops.Kind.waiting, .broker, .missing], "1 of 3 positions has no stop"),
    ([FunnelStops.Kind.waiting, .broker], "1 of 2 stops waiting for the broker"),
    ([FunnelStops.Kind.broker, .unknown, .bot], "1 of 3 positions has no stop"),
  ])
  func worst(_ kinds: [FunnelStops.Kind], _ words: String) throws {
    let stops = try #require(FunnelStops(kinds, bought: 9))
    #expect(stops.chips.first?.kind.isProblem == true)
    #expect(headline(stops) == words)
  }

  @Test("Bought never counts fewer trades than positions open")
  func boughtAtLeastOpen() throws {
    #expect(try #require(FunnelStops([.broker, .broker], bought: 1)).bought == 2)
  }

  @Test("A recorded day, or a status not read, says how many were bought and nothing of the open ones")
  func unsaid() throws {
    let stops = try #require(FunnelStops(status: nil, flow: nil, bought: 8))
    #expect(stops.open == nil)
    #expect(headline(stops) == "8 bought")
  }

  @Test("From the status: the open position's own stop, whatever the day's trades had")
  func fromStatus() throws {
    let flow = try Wire.decoder().decode(FlowV1.self, from: fixture("flow-v1.refused.json"))
    let read = try Wire.decoder().decode(StatusResponseV1.self, from: fixture("status-response-v1.watched-stop.json"))
    let stops = try #require(FunnelStops(status: try #require(read.status), flow: flow, bought: 3))
    #expect(stops.chips == [.init(kind: .bot, count: 1)])
    #expect(headline(stops) == "3 bought · 1 open, protected")
  }

  @Test("A position without a stop reads as refused only while the flow's refused stop is still open", arguments: [
    (false, FunnelStops.Kind.refused), (true, .missing),
  ])
  func refused(closed: Bool, kind: FunnelStops.Kind) throws {
    let status = try Self.status(stop: "missing", sample: "status-response-v1.json")
    let symbol = try #require(status.positions.first?.symbol)
    var json = try #require(JSONSerialization.jsonObject(with: fixture("flow-v1.refused.json")) as? [String: Any])
    let stop = try #require((json["stops"] as? [[String: Any]])?.first { $0["state"] as? String == "refused" })
    json["stops"] = [stop.merging(["symbol": symbol, "closed_at": closed ? "2026-11-16T14:01:00.123Z" : NSNull()]) { $1 }]
    let flow = try Wire.decoder().decode(FlowV1.self, from: JSONSerialization.data(withJSONObject: json))
    let stops = try #require(FunnelStops(status: status, flow: flow, bought: 3))
    #expect(stops.chips == [.init(kind: kind, count: 1)])
  }

  @Test("A position the bot is selling has no stop on purpose: nothing is said of the open ones")
  func selling() throws {
    let read = try Wire.decoder().decode(StatusResponseV1.self, from: fixture("status-response-v1.close-selling.json"))
    let status = try #require(read.status)
    #expect(status.positions.count == 1 && status.isClosing(status.positions[0].symbol))
    let stops = try #require(FunnelStops(status: status, flow: nil, bought: 3))
    #expect(stops.open == nil && stops.chips.isEmpty)
    #expect(headline(stops) == "3 bought")
  }

  /// The status of `sample` with its positions' stops in `stop`.
  private static func status(stop: String, sample: String) throws -> StatusV1 {
    var json = try #require(JSONSerialization.jsonObject(with: fixture(sample)) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    status["positions"] = try #require(status["positions"] as? [[String: Any]]).map { position in
      let held = position["stop"] as? [String: Any] ?? [:]
      return position.merging(["stop": held.merging(["state": stop]) { $1 }]) { $1 }
    }
    json["status"] = status
    let read = try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
    return try #require(read.status)
  }

  @Test("A chip's words carry the count in bold")
  func chipWords() {
    #expect(String(localized: FunnelStopText.chip(.broker, count: 8)) == "**8** at broker")
  }

  @Test("The flow decodes a refused stop")
  func decodesRefused() throws {
    let json = #"{"trade_id":"t-1","symbol":"SOFI","state":"refused","filled_at":"2026-11-16T14:00:00.123Z","#
      + #""stop_confirmed_at":null,"closed_at":null}"#
    let data = Data(json.utf8)
    let stop = try Wire.decoder().decode(FlowStopV1.self, from: data)
    #expect(stop.state == .refused)
  }

  @Test("A stop state newer than the app reads as unknown, never blanks the flow")
  func newerStateIsUnknown() throws {
    let states = try Wire.decoder().decode([FlowStopState].self, from: Data(#"["refused","held_by_moon"]"#.utf8))
    #expect(states == [.refused, .unknown])
  }
}
