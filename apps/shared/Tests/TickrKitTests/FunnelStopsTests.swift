import Foundation
import Testing
@testable import TickrKit

/// The funnel's stop line (board PFunnelStops, variant A): chips by kind, a problem's first, and the
/// headline that names the worst problem.
@Suite struct FunnelStopsTests {
  @Test("No buy, no line")
  func none() {
    #expect(FunnelStops(stops: [], bought: 0) == nil)
    #expect(FunnelStops(stops: [], bought: nil) == nil)
  }

  @Test("Every stop at the broker: one chip, all protected")
  func allBroker() throws {
    let stops = try #require(FunnelStops(stops: Array(repeating: .verified, count: 9), bought: 9))
    #expect(stops.chips == [.init(kind: .broker, count: 9)])
    #expect(stops.problem == nil)
    #expect(String(localized: stops.headline) == "9 bought · all protected")
  }

  @Test("Broker and bot: two chips that sum to the trades bought")
  func mixed() throws {
    let states: [FlowStopState] = Array(repeating: .verified, count: 8) + [.watched]
    let stops = try #require(FunnelStops(stops: states, bought: 9))
    #expect(stops.chips == [.init(kind: .broker, count: 8), .init(kind: .bot, count: 1)])
    #expect(stops.chips.map(\.count).reduce(0, +) == stops.bought)
  }

  @Test("A refused stop leads: its chip first and the headline names it")
  func refused() throws {
    let stops = try #require(FunnelStops(stops: [.verified, .refused, .verified], bought: 3))
    #expect(stops.chips.first == .init(kind: .refused, count: 1))
    #expect(String(localized: stops.headline) == "1 of 3 stops refused by the broker")
  }

  @Test("The worst problem wins the headline", arguments: [
    ([FlowStopState.pending, .neverVerified], "1 of 2 stops waiting for the broker"),
    ([FlowStopState.neverVerified, .verified], "1 closed before its stop was confirmed"),
    ([FlowStopState.unknown, .verified], "1 of 2 positions has no stop"),
  ])
  func worst(_ states: [FlowStopState], _ headline: String) throws {
    let stops = try #require(FunnelStops(stops: states, bought: states.count))
    #expect(String(localized: stops.headline) == headline)
  }

  @Test("Bought never counts fewer trades than stops read")
  func boughtAtLeastStops() throws {
    let stops = try #require(FunnelStops(stops: [.verified, .verified], bought: 1))
    #expect(stops.bought == 2)
  }

  @Test("A trade bought without a stop record counts as unknown, never as protected")
  func unrecordedTradeIsUnknown() throws {
    let stops = try #require(FunnelStops(stops: Array(repeating: .verified, count: 8), bought: 9))
    #expect(stops.bought == 9)
    #expect(stops.chips.map(\.kind) == [.unknown, .broker])
    #expect(stops.chips.map(\.count) == [1, 8])
    #expect(stops.problem?.kind == .unknown)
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

  @Test("Open positions: a missing stop shows as unknown and leads, counted against the positions")
  func open() throws {
    let stops = try #require(FunnelStops(open: [.verified, .missing, .watched]))
    #expect(stops.chips.map(\.kind) == [.unknown, .broker, .bot])
    #expect(String(localized: stops.headline) == "1 of 3 positions has no stop")
    #expect(FunnelStops(open: []) == nil)
  }
}
