import Foundation
import Testing
@testable import TickrKit

@Suite("Replay of a day")
struct ChartReplayTests {
  /// 09:00 New York on the replayed day, the first captured minute.
  static let base = "2026-11-16T14:"

  static func time(_ minute: Int, _ second: Int = 0) -> String {
    base + String(format: "%02d:%02d.000Z", minute, second)
  }

  static func date(_ minute: Int, _ second: Int = 0) throws -> Date {
    try Wire.decoder().decode(WireTime.self, from: Data("\"\(time(minute, second))\"".utf8)).date
  }

  /// Minutes 0 to 39 but 5, which nobody traded in; each closes at 10 plus a hundredth a minute.
  static func bars() throws -> BarsV1 {
    let rows = (0..<40).filter { $0 != 5 }.map { minute in
      let close = String(format: "%.2f", 10 + Double(minute) / 100)
      return """
        {"start": "\(time(minute))", "open": "10.00", "high": "10.50", "low": "9.90", "close": "\(close)", "volume": "100"}
        """
    }
    let json = """
      {"environment": "test", "symbol": "ABCD", "day": "2026-11-16", "bars": [\(rows.joined(separator: ","))],
       "api_version": 1}
      """
    return try Wire.decoder().decode(BarsV1.self, from: Data(json.utf8))
  }

  static func trade(
    _ id: String, _ opened: String, _ closed: String, prices: (entry: String, exit: String), result: String,
    symbol: String = "ABCD"
  ) throws -> DayTrade {
    let json = """
      {"trade_id": "\(id)", "symbol": "\(symbol)", "quantity": "100", "entry_price": "\(prices.entry)",
       "exit_price": "\(prices.exit)", "opened_at": "\(opened)", "closed_at": "\(closed)",
       "exit_reason": "stopped-out", "stop_price": "9.50", "planned_loss_usd": "50",
       "result_gross_usd": "\(result)", "stop_confirmed_after_seconds": null, "mae_usd": null, "mfe_usd": null,
       "entry": {"client_order_id": null, "intent_at": null, "sent_at": null, "send_outcome": null,
                 "latest_outcome": null, "sends": null, "filled_at": null},
       "entry_cause": null, "prices_after": [], "prices_after_cause": null, "overshoot_usd": null,
       "overshoot_r": null, "overshoot_cause": null, "strategy": null}
      """
    return try Wire.decoder().decode(DayTrade.self, from: Data(json.utf8))
  }

  static func stop(_ seq: Int, _ at: String, _ kind: String, _ price: String, symbol: String = "ABCD") throws -> DayEventV1 {
    let json = """
      {"seq": \(seq), "at": "\(at)", "kind": "\(kind)", "symbol": "\(symbol)", "leg": null, "quantity": null,
       "price": null, "stop_price": "\(price)", "subject": null, "cause": null}
      """
    return try Wire.decoder().decode(DayEventV1.self, from: Data(json.utf8))
  }

  /// Bought at 09:20:30, sold at 09:25:10; bought again at 09:30:00 and sold at 09:35:59.
  static func replay(events: Bool = true) throws -> ChartReplay {
    let trades = [
      try trade("b", time(30), time(35, 59), prices: ("10.30", "10.35"), result: "5"),
      try trade("a", time(20, 30), time(25, 10), prices: ("10.20", "10.10"), result: "-10"),
      try trade("x", time(1), time(2), prices: ("1", "2"), result: "100", symbol: "WXYZ"),
    ]
    let stops = [
      try stop(1, time(20, 10), "entry-sent", "9.70"), try stop(2, time(22, 5), "stop-moved", "9.80"),
      try stop(3, time(23, 0), "stop-moved", "1.00", symbol: "WXYZ"),
      try stop(4, time(29, 50), "entry-sent", "9.90"), try stop(5, time(32, 40), "stop-moved", "10.00"),
    ]
    return try #require(ChartReplay(bars: try bars(), trades: trades, events: events ? stops : []))
  }

  @Test("A frame shows only what was known by its moment")
  func frames() throws {
    let replay = try Self.replay()
    #expect(replay.length == 40)
    let before = replay.frame(at: try Self.date(20))
    #expect(before.bars.count == 19)
    #expect(before.fills.isEmpty && before.position == nil)

    let held = replay.frame(at: try Self.date(21))
    #expect(held.bars.last?.start.date == (try Self.date(20)))
    #expect(held.fills.map(\.bought) == [true])
    #expect(held.position?.trade.id == "a")
    #expect(held.position?.result == 0)

    let after = replay.frame(at: try Self.date(26))
    #expect(after.position == nil)
    #expect(after.closed.map(\.id) == ["a"])
    #expect(after.closedResult == -10)
    #expect(replay.frame(at: replay.end).closedResult == -5)
  }

  @Test("The stop stands where it was last put, each trade with its own")
  func stopMoves() throws {
    let replay = try Self.replay()
    func stop(_ minute: Int) throws -> Decimal? { replay.frame(at: try Self.date(minute)).position?.stop }
    #expect(try stop(21) == Decimal(string: "9.70"))
    #expect(try stop(23) == Decimal(string: "9.80"))
    #expect(try stop(31) == Decimal(string: "9.90"))
    #expect(try stop(33) == 10)
    #expect(try Self.replay(events: false).frame(at: try Self.date(33)).position?.stop == Decimal(string: "9.50"))
  }

  @Test("A refused order and an unknown event move no stop; of two at one time the later one counts")
  func stopSources() throws {
    let trades = [try Self.trade("a", Self.time(20, 30), Self.time(35), prices: ("10.20", "10.10"), result: "-10")]
    let events = [
      try Self.stop(5, Self.time(24), "stop-moved", "9.80"), try Self.stop(4, Self.time(24), "stop-placed", "9.70"),
      try Self.stop(6, Self.time(25), "order-refused", "9.95"), try Self.stop(7, Self.time(26), "stop-dreamt", "9.99"),
    ]
    let replay = try #require(ChartReplay(bars: try Self.bars(), trades: trades, events: events))
    #expect(replay.frame(at: try Self.date(30)).position?.stop == Decimal(string: "9.80"))
  }

  @Test("A day without a candle has no replay")
  func empty() throws {
    let json = #"{"environment": "test", "symbol": "ABCD", "day": "2026-11-16", "bars": [], "api_version": 1}"#
    let bars = try Wire.decoder().decode(BarsV1.self, from: Data(json.utf8))
    #expect(ChartReplay(bars: bars, trades: [], events: []) == nil)
  }

  @Test("It opens shortly before the first purchase, or at the first candle of a day without one")
  func opening() throws {
    let player = ReplayPlayer(try Self.replay())
    #expect(player.moment == (try Self.date(6)))
    #expect(player.playing)
    let quiet = ReplayPlayer(try #require(ChartReplay(bars: try Self.bars(), trades: [], events: [])))
    #expect(quiet.moment == (try Self.date(1)))
  }

  @Test("It plays whole minutes at its speed and stops at the end")
  func playing() throws {
    var player = ReplayPlayer(try Self.replay())
    player.advance(0.4)
    #expect(player.moment == (try Self.date(6)))
    player.advance(0.2)
    #expect(player.moment == (try Self.date(7)))
    player.nextSpeed()
    #expect(player.speed == 5)
    player.advance(2)
    #expect(player.moment == (try Self.date(17)))
    player.advance(60)
    #expect(player.atEnd && !player.playing)
    #expect(player.share == 1)
    player.toggle()
    #expect(player.playing)
    #expect(player.moment == (try Self.date(1)))
  }

  @Test("The next speed after the fastest is the slowest")
  func speeds() throws {
    var player = ReplayPlayer(try Self.replay())
    var seen = [player.speed]
    for _ in ReplayPlayer.speeds.dropFirst() {
      player.nextSpeed()
      seen.append(player.speed)
    }
    #expect(seen == [2, 5, 15, 60, 1])
  }

  @Test("The bar and the steps pause it and stay within the day")
  func moving() throws {
    var player = ReplayPlayer(try Self.replay())
    player.seek(0.5)
    #expect(!player.playing)
    #expect(player.moment == (try Self.date(20)))
    player.step(-1)
    #expect(player.moment == (try Self.date(19)))
    #expect(player.minute == (try Self.date(18)))
    player.seek(-1)
    #expect(player.moment == (try Self.date(1)))
    player.seek(2)
    #expect(player.atEnd)
  }

  @Test("Next goes from purchase to sale, then to the end")
  func nextFill() throws {
    var player = ReplayPlayer(try Self.replay())
    var moments: [Date] = []
    for _ in 0..<5 {
      player.skipToNextFill()
      moments.append(player.moment)
    }
    #expect(moments == [try Self.date(21), try Self.date(26), try Self.date(31), try Self.date(36), try Self.date(40)])
    #expect(!player.playing)
  }
}
