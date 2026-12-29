import Foundation
import SwiftUI
import Testing
import TickrDesign
@testable import TickrKit
@testable import TickrScreens

@Suite("Trade marks and position levels on the chart")
struct ChartMarkersTests {
  @Test("Each closed trade has an entry and an exit mark coloured by its result")
  func marks() throws {
    let trades = try fixture(DayV1.self, "day-v1.json").trades
    let marks = ChartMarkers.marks(trades: trades, place: { $0 })
    #expect(marks.count == trades.count * 2)
    let loser = try #require(trades.first { $0.resultGrossUsd.value < 0 })
    let winner = try #require(trades.first { $0.resultGrossUsd.value > 0 })
    let loserMarks = marks.filter { $0.id.trade == loser.tradeId }
    #expect(loserMarks.map(\.kind) == [.entry, .exitLoss])
    #expect(loserMarks[0].time == loser.openedAt.date)
    #expect(loserMarks[1].time == loser.closedAt.date)
    #expect(loserMarks[1].price == ChartMarkers.double(loser.exitPrice.value))
    #expect(marks.filter { $0.id.trade == winner.tradeId }.map(\.kind) == [.entry, .exitWin])
  }

  @Test("Marks sit at their drawn times on candles drawn back to back; one before the first candle has none")
  func marksAtDrawnTimes() throws {
    let trades = try fixture(DayV1.self, "day-v1.json").trades
    let trade = try #require(trades.first)
    let shift: TimeInterval = 3_600
    let marks = ChartMarkers.marks(trades: [trade], place: { $0 == trade.openedAt.date ? nil : $0 - shift })
    #expect(marks.map(\.kind).count == 1)
    #expect(marks.first?.time == trade.closedAt.date - shift)
  }

  @Test("No position, no levels")
  func noPosition() {
    #expect(ChartMarkers.levels(holding: nil, place: { $0 }).isEmpty)
  }

  @Test("An open position shows its entry and its stop; an unverified stop is marked so")
  func levels() throws {
    let position = try #require(try fixture(StatusResponseV1.self, "status-response-v1.json").status?.position)
    let levels = ChartMarkers.levels(holding: ChartHolding(position, in: nil, current: true), place: { $0 })
    #expect(levels.map(\.kind) == [.entry, position.stop.state == .verified ? .stop : .stopUnverified])
    #expect(levels[0].price == ChartMarkers.double(position.entryPrice.value))
    #expect(levels[0].since == position.openedAt.date)
    let quantity = Format.quantity(position.quantity.value)
    #expect(
      String(localized: levels[0].label)
        == String(localized: L10n.Chart.positionLine(quantity, Format.price(position.entryPrice.value))))
    let stop = try #require(position.stop.price).value
    let stopLabel = position.stop.state == .verified
      ? L10n.Chart.stopLine(quantity, Format.price(stop)) : L10n.Chart.stopLineUnverified(quantity, Format.price(stop))
    #expect(String(localized: levels[1].label) == String(localized: stopLabel))
  }

  @Test("A stop the broker has not confirmed reads unverified; a changed quantity changes every level's key")
  func unverifiedAndQuantity() throws {
    let verified = try position(quantity: "10", stopState: "verified")
    let pending = try position(quantity: "10", stopState: "pending")
    let fewer = try position(quantity: "4", stopState: "verified")
    let stop = try #require(pending.stop.price).value
    let levels = ChartMarkers.levels(holding: ChartHolding(pending, in: nil, current: true), place: { $0 })
    #expect(levels.map(\.kind) == [.entry, .stopUnverified])
    #expect(String(localized: levels[1].label)
      == String(localized: L10n.Chart.stopLineUnverified(Format.quantity(10), Format.price(stop))))
    let before = ChartMarkers.levels(holding: ChartHolding(verified, in: nil, current: true), place: { $0 }).map(\.key)
    let after = ChartMarkers.levels(holding: ChartHolding(fewer, in: nil, current: true), place: { $0 }).map(\.key)
    #expect(before.count == after.count)
    for (old, new) in zip(before, after) { #expect(old != new) }
  }

  /// The status fixture's position with `quantity` and its stop in `stopState`.
  private func position(quantity: String, stopState: String) throws -> Position {
    let data = try Data(contentsOf: fixturesDir.appendingPathComponent("status-response-v1.json"))
    var json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    var position = try #require(status["position"] as? [String: Any])
    var stop = try #require(position["stop"] as? [String: Any])
    stop["state"] = stopState
    position["stop"] = stop
    position["quantity"] = quantity
    status["position"] = position
    json["status"] = status
    let edited = try JSONSerialization.data(withJSONObject: json)
    return try #require(try Wire.decoder().decode(StatusResponseV1.self, from: edited).status?.position)
  }

  /// The decisions fixture with its first decision (a WATCH at 15:00, no price) turned into an EXIT.
  private func decisions() throws -> [DecisionV1] {
    let url = fixturesDir.appendingPathComponent("decisions-v1.json")
    let text = try String(contentsOf: url, encoding: .utf8)
      .replacingOccurrences(of: "\"WATCH\"", with: "\"EXIT\"")
    return try Wire.decoder().decode(DecisionsV1.self, from: Data(text.utf8)).decisions
  }

  @Test("ENTER and EXIT decisions are marked: an ENTER at its entry, an EXIT at its candle's close")
  func decisionMarks() throws {
    let decisions = try decisions()
    let start = decisions[0].at.date
    let candle = Candle(start: start, end: start.addingTimeInterval(60), open: 12.3, high: 12.4, low: 12.2,
      close: 12.35, volume: 1000)
    let marks = ChartMarkers.decisionMarks(decisions: decisions, real: [candle], place: { $0 })
    // The fixture's second decision is a shadow strategy's ENTER: it never trades, so no mark.
    #expect(marks.map(\.id) == [0, 2])
    #expect(marks.map(\.action) == [.exit, .enter])
    #expect(marks[0].price == 12.35)
    #expect(marks[0].hollow == false)
    // The fixture's third decision: the strategy's own ENTER, refused by the platform.
    #expect(marks[1].price == ChartMarkers.double(try #require(decisions[2].entryPrice).value))
    #expect(marks[1].skipped == true)
    #expect(marks[1].hollow == true)
  }

  @Test("The strategy's ENTER with a what-if entry was not taken: it is marked skipped and hollow")
  func skippedEnter() throws {
    let url = fixturesDir.appendingPathComponent("decisions-v1.json")
    let text = try String(contentsOf: url, encoding: .utf8)
      .replacingOccurrences(of: "\"observer\": true", with: "\"observer\": false")
    let decisions = try Wire.decoder().decode(DecisionsV1.self, from: Data(text.utf8)).decisions
    let mark = try #require(ChartMarkers.decisionMarks(decisions: decisions, real: [], place: { $0 }).first)
    #expect(mark.action == .enter)
    #expect(mark.skipped == true)
    #expect(mark.hollow == true)
    let expected = L10n.Chart.skippedMark(String(localized: Verdict.enter.title))
    #expect(String(localized: mark.label) == String(localized: expected))
  }

  /// An ENTER at `minute` past 15:00 UTC on the fixtures' day, with its what-if entry if it has one.
  private func enter(_ minute: Int, admission: String, observer: Bool = false, entry: String? = nil) throws
    -> DecisionV1 {
    let json = """
      {"at": "2026-11-16T15:\(String(format: "%02d", minute)):30.000Z", "action": "ENTER",
       "strategy": {"name": "price-action", "version": "2"}, "observer": \(observer), "checks": [],
       "entry_price": \(entry.map { "\"\($0)\"" } ?? "null"), "stop_price": null, "admission": "\(admission)",
       "refusal_cause": null, "refusal": null}
      """
    return try Wire.decoder().decode(DecisionV1.self, from: Data(json.utf8))
  }

  @Test("A filled ENTER sits at its entry price; an unfilled, a refused and a skipped one do not move to it")
  func filledEnter() throws {
    let decisions = [
      try enter(0, admission: "taken"),
      try enter(1, admission: "taken", observer: true),
      try enter(2, admission: "taken"),
      try enter(3, admission: "refused"),
      try enter(4, admission: "refused", entry: "11.25"),
    ]
    let start = decisions[0].at.date
    let candle = Candle(start: start, end: start.addingTimeInterval(600), open: 12.3, high: 12.4, low: 12.2,
      close: 12.35, volume: 1000)
    let filled = EntryFill(at: decisions[4].at.date.addingTimeInterval(1), price: 9.5)
    let marks = ChartMarkers.decisionMarks(decisions: decisions, real: [candle], fills: [filled], place: { $0 })
    // The second decision is a shadow strategy's: no mark. The fill comes after the second taken
    // ENTER, so it is that one's.
    #expect(marks.map(\.id) == [0, 2, 3, 4])
    #expect(marks.map(\.price) == [12.35, 9.5, 12.35, 11.25])
  }

  @Test("The strategy's first WATCH is marked at its candle's close; a WATCH after IGNORE bars is the same watch")
  func watchMarks() throws {
    let url = fixturesDir.appendingPathComponent("decisions-v1.json")
    let watch = try Wire.decoder().decode(DecisionsV1.self, from: Data(contentsOf: url)).decisions
      .filter { $0.action == .watch }
    let first = try #require(watch.first)
    let start = first.at.date
    let candle = Candle(start: start, end: start.addingTimeInterval(60), open: 12.3, high: 12.4, low: 12.2,
      close: 12.35, volume: 1000)
    // The same WATCH twice in a row (as after an IGNORE bar in between) is one mark.
    let marks = ChartMarkers.decisionMarks(decisions: watch + watch, real: [candle], place: { $0 })
    #expect(marks.map(\.action) == [.watch])
    #expect(marks[0].price == 12.35)
    #expect(marks[0].id == 0)
  }

  @Test("A decision with no price and no candle around it has no mark; a WATCH without a candle neither")
  func decisionWithoutCandle() throws {
    let marks = ChartMarkers.decisionMarks(decisions: try decisions(), real: [], place: { $0 })
    // Only the strategy's skipped ENTER has its own price; the shadow strategy's ENTER is left out.
    #expect(marks.map(\.action) == [.enter])
    let watch = try fixture(DecisionsV1.self, "decisions-v1.json").decisions.filter { $0.action == .watch }
    #expect(ChartMarkers.decisionMarks(decisions: watch, real: [], place: { $0 }).isEmpty)
  }

  @Test("The highest high and lowest low on screen are plain tags on the price axis, one for a flat stretch")
  @MainActor
  func extremeTags() {
    let start = Date(timeIntervalSince1970: 0)
    let candles = [(12.40, 12.10), (12.80, 12.30), (12.50, 11.90)].enumerated().map { index, range in
      Candle(start: start.addingTimeInterval(Double(index) * 60), end: start.addingTimeInterval(Double(index + 1) * 60),
        open: 12.3, high: range.0, low: range.1, close: 12.3, volume: 1000)
    }
    let tags = CandleChart.extremeTags(candles, in: candles.indices)
    #expect(tags.map(\.value) == [12.80, 11.90])
    #expect(tags.filter { !$0.plain }.isEmpty)
    #expect(tags[0].text == String(localized: L10n.Chart.highTag(Money.price(12.80 as Double))))
    // Only the candles on screen count.
    #expect(CandleChart.extremeTags(candles, in: 0..<1).map(\.value) == [12.40, 12.10])
    // Written as the scale writes them while symbols are compared.
    #expect(CandleChart.extremeTags(candles, in: candles.indices) { _ in "+4.2%" }.map(\.text)
      == [String(localized: L10n.Chart.highTag("+4.2%")), String(localized: L10n.Chart.lowTag("+4.2%"))])
    let flat = [Candle(start: start, end: start.addingTimeInterval(60), open: 5, high: 5, low: 5, close: 5, volume: 1)]
    #expect(CandleChart.extremeTags(flat, in: flat.indices).count == 1)
  }

  @Test("The price's tag follows the bid by itself; other tags stay")
  @MainActor
  func priceTagFollowsTheBid() {
    let price = AxisTag(value: 22.16, text: "22.16", color: .clear, isPrice: true)
    #expect(price.following(22.26).value == 22.26)
    #expect(price.following(22.26).text == Money.price(22.26 as Double))
    #expect(price.following(nil).value == 22.16)
    #expect(AxisTag(value: 21, text: "21.00", color: .clear).following(22.26).value == 21)
  }

  @Test("The chart is drawn again once the price's tag nears a label on screen, whatever the scale's span")
  @MainActor
  func tagLeavesItsRoom() {
    // Two cents: 20 points on a minute chart of 40 cents, under a point on a chart of ten dollars.
    #expect(CandleChart.tagLeft(22.16, now: 22.18, scale: 22...22.4, height: 400))
    #expect(!CandleChart.tagLeft(22.16, now: 22.18, scale: 20...30, height: 400))
    // Eight points still have room.
    #expect(!CandleChart.tagLeft(22.16, now: 22.168, scale: 22...22.4, height: 400))
    #expect(!CandleChart.tagLeft(22.16, now: 22.18, scale: 22...22, height: 400))
  }

  @Test("The chart is drawn again as the price's tag comes onto its scale or leaves it, by however little")
  @MainActor
  func tagCrossesAnEdge() {
    let scale = 22...22.4
    // Four points over the top edge, then over the bottom one, both ways.
    #expect(CandleChart.tagLeft(22.402, now: 22.398, scale: scale, height: 400))
    #expect(CandleChart.tagLeft(22.398, now: 22.402, scale: scale, height: 400))
    #expect(CandleChart.tagLeft(21.998, now: 22.002, scale: scale, height: 400))
    #expect(CandleChart.tagLeft(22.002, now: 21.998, scale: scale, height: 400))
    // The same four points off the scale move no tag.
    #expect(!CandleChart.tagLeft(22.41, now: 22.406, scale: scale, height: 400))
    #expect(!CandleChart.tagLeft(21.99, now: 21.994, scale: scale, height: 400))
  }
}
