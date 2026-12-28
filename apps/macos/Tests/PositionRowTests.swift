import Foundation
import SwiftUI
import Testing
import TickrDesign
@testable import TickrKit
@testable import TickrScreens

@Suite("An open position's price and R, fresh or as of the newest bar")
struct PositionRowTests {
  @Test("A stale bar keeps the current figures empty but still gives R as of that bar")
  func staleBar() throws {
    let position = try #require(try fixture(StatusResponseV1.self, "status-response-v1.json").status?.position)
    let close = position.entryPrice.value
    let stale = PositionRow(position: position, lastBarClose: nil, lastBarAt: Date(), closes: [], latestClose: close)
    #expect(stale.resultR == nil)
    #expect(stale.unrealized == nil)
    #expect(stale.latestResultR == Risk.multiple(entry: stale.entry, stop: stale.stop, price: close))
    let fresh = PositionRow(position: position, lastBarClose: close, lastBarAt: Date(), closes: [], latestClose: close)
    #expect(fresh.resultR == fresh.latestResultR)
  }

  @Test("In the trades table a stale open position shows its figures as of that bar, greyed")
  func staleTradeRow() throws {
    let position = try #require(try fixture(StatusResponseV1.self, "status-response-v1.json").status?.position)
    let close = position.entryPrice.value + 1
    let stale = TradeRow.open(
      PositionRow(position: position, lastBarClose: nil, lastBarAt: Date(), closes: [], latestClose: close))
    #expect(stale.isStale)
    #expect(stale.resultR != nil)
    #expect(stale.resultRColor == Palette.textQuaternary)
    let fresh = TradeRow.open(
      PositionRow(position: position, lastBarClose: close, lastBarAt: Date(), closes: [], latestClose: close))
    #expect(!fresh.isStale)
    #expect(fresh.resultRColor == Palette.result(try #require(fresh.resultR)))
  }

  @Test("In the trades table a position without a stop price says its stop's state once")
  @MainActor func openLine() throws {
    #expect(try Self.line(state: "verified", price: "11.90").hasSuffix(" · stop 11.90"))
    let line = try Self.line(state: "missing", price: nil)
    #expect(line.hasSuffix(" · No stop"))
    #expect(!line.contains("stop No stop"))
  }

  /// The trades table's line of the fixture's first position, its stop in `state` at `price`.
  @MainActor private static func line(state: String, price: String?) throws -> String {
    let data = try Data(contentsOf: fixturesDir.appendingPathComponent("status-response-v1.json"))
    var response = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(response["status"] as? [String: Any])
    var positions = try #require(status["positions"] as? [[String: Any]])
    var stop = try #require(positions[0]["stop"] as? [String: Any])
    stop["state"] = state
    stop["price"] = price.map { $0 as Any } ?? NSNull()
    positions[0]["stop"] = stop
    status["positions"] = positions
    response["status"] = status
    let read = try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: response))
    let position = try #require(read.status?.positions.first)
    let row = PositionRow(position: position, lastBarClose: nil, lastBarAt: Date(), closes: [])
    return String(localized: OpenLine.text(row, stopTitle: AppModel.stopTitle(position, in: read.status, current: true)))
  }

  @Test("A position the bot is selling reads Closing in place of its missing stop; a stuck close names the stop", arguments: [
    ("status-response-v1.close-selling.json", true), ("status-response-v1.close-refused.json", false),
    ("status-response-v1.json", false),
  ])
  @MainActor
  func stopTitle(sample: String, closing: Bool) throws {
    let status = try #require(try fixture(StatusResponseV1.self, sample).status)
    let position = try #require(status.positions.first)
    #expect(AppModel.stopTitle(position, in: status, current: true)
      == (closing ? String(localized: CloseStepText.closing) : position.stop.state.title))
    #expect(AppModel.stopTitle(position, in: nil, current: true) == position.stop.state.title)
  }

  @Test("A silent bot's stop at the broker reads when it was last checked, never confirmed")
  @MainActor
  func silentBotsStop() throws {
    let status = try #require(try fixture(StatusResponseV1.self, "status-response-v1.json").status)
    let position = try #require(status.positions.first { $0.stop.state == .verified })
    let read = try #require(status.freshness.lastBrokerReadAt?.date)
    let title = AppModel.stopTitle(position, in: status, current: false)
    #expect(title == String(localized: L10n.Stop.checked(ClockText.seconds(read))))
    #expect(title != AppModel.stopTitle(position, in: status, current: true))
  }

  @Test("A silent bot's open line has only its stop in amber")
  @MainActor
  func silentBotsLine() throws {
    let status = try #require(try fixture(StatusResponseV1.self, "status-response-v1.json").status)
    let position = try #require(status.positions.first { $0.stop.price != nil })
    let row = PositionRow(position: position, lastBarClose: nil, lastBarAt: Date(), closes: [])
    let line = OpenLine.oldText(row, stopTitle: "")
    let amber = line.runs.filter { $0.swiftUI.foregroundColor == Palette.warningText }
      .map { String(line[$0.range].characters) }
    let stop = try #require(row.stop)
    #expect(amber == [String(localized: L10n.Risk.slotStop(Format.price(stop)))])
    #expect(String(line.characters) == String(localized: OpenLine.text(row, stopTitle: "")))
  }
}

@Suite("When the newest captured bar is still the current price")
@MainActor
struct BarCurrentTests {
  /// The server's `status_stale_seconds` in these tests.
  static let stale: TimeInterval = 15

  @Test("Current until the next bar is overdue: one bar plus the stale allowance after its close")
  func window() {
    let start = Date(timeIntervalSince1970: 1_000_000)
    let close = start.addingTimeInterval(AppModel.barSeconds)
    let lastCurrent = close.addingTimeInterval(AppModel.barSeconds + Self.stale)
    #expect(AppModel.barIsCurrent(start: start, now: close, staleSeconds: Self.stale))
    // Mid-way to the next bar's close, the newest completed bar is still the current one.
    #expect(AppModel.barIsCurrent(start: start, now: close.addingTimeInterval(AppModel.barSeconds / 2),
      staleSeconds: Self.stale))
    #expect(AppModel.barIsCurrent(start: start, now: lastCurrent, staleSeconds: Self.stale))
    #expect(!AppModel.barIsCurrent(start: start, now: lastCurrent.addingTimeInterval(1), staleSeconds: Self.stale))
  }

  @Test("An old bar still gives a result, greyed, instead of a blank")
  func staleResult() throws {
    let position = try #require(try fixture(StatusResponseV1.self, "status-response-v1.json").status?.position)
    let close = position.entryPrice.value + 1
    let stale = PositionRow(position: position, lastBarClose: nil, lastBarAt: Date(), closes: [], latestClose: close)
    #expect(stale.isStale)
    #expect(stale.unrealized == nil)
    #expect(stale.latestUnrealized == position.quantity.value)
    let fresh = PositionRow(position: position, lastBarClose: close, lastBarAt: Date(), closes: [], latestClose: close)
    #expect(!fresh.isStale)
    #expect(fresh.unrealized == fresh.latestUnrealized)
  }

  @Test("The live bid is the price over any bar: result, R and the line follow it, and it is never stale")
  func livePrice() throws {
    let position = try #require(try fixture(StatusResponseV1.self, "status-response-v1.json").status?.position)
    let quotes = try fixture(QuotesResponseV1.self, "quotes-response-v1.json")
    let quote = try #require(quotes.quotes.quotes.first)
    let live = try #require(LivePrice(quote: quote, now: quote.quotedAt.date, maxAgeSeconds: 60))
    let close = position.entryPrice.value
    let row = PositionRow(position: position, lastBarClose: nil, lastBarAt: Date(), closes: [close],
      latestClose: close, live: live)
    #expect(row.price == live.bid)
    #expect(!row.isStale)
    #expect(row.unrealized == (live.bid - row.entry) * row.quantity)
    #expect(row.resultR == Risk.multiple(entry: row.entry, stop: row.stop, price: live.bid))
    #expect(row.line == [close, live.bid])
  }
}
