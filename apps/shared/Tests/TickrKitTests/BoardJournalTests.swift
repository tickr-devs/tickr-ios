import Foundation
import Testing
@testable import TickrKit

@Suite struct BoardJournalTests {
  func lines() throws -> [Board.Event] {
    let document = try Wire.decoder().decode(DayEventsV1.self, from: fixture("day-events-v1.json"))
    return Board.journal(document, price: { "\($0)" })
  }

  /// Every event of the fixture becomes a line, newest first, with no code of the bot in it.
  @Test func newestFirstInWords() throws {
    let shown = try lines()
    #expect(shown.count == 8)
    #expect(shown.map(\.time) == shown.map(\.time).sorted(by: >))
    #expect(shown.first?.id == "journal-752")
    #expect(shown.allSatisfy { !$0.text.contains("stopped-out") && !$0.text.contains("entry-stop") })
  }

  @Test func eachKindReadsAsItsLine() throws {
    let byID = Dictionary(uniqueKeysWithValues: try lines().map { ($0.id, $0) })
    let started = try #require(byID["journal-700"])
    #expect(started.text == "Started · price-action v1" && started.tone == .blue)
    let entry = try #require(byID["journal-729"])
    #expect(entry.text == "ABCD 100 @ 4.12 · stop 3.95" && entry.tone == .teal)
    let bought = try #require(byID["journal-733"])
    #expect(bought.tag == "BOUGHT" && bought.text == "ABCD 100 @ 4.11")
    #expect(byID["journal-736"]?.tag == "STOP SET")
    #expect(byID["journal-741"]?.text == "ABCD · to 4.02")
    #expect(byID["journal-750"]?.tone == .amber)
    // A refused command's cause is read from its codes, in the person's language.
    let refused = try #require(byID["journal-752"])
    #expect(refused.tone == .amber && refused.text.hasPrefix(Board.commandTitle(.flatten)))
  }

  /// An entry that never filled bought nothing, so its line never says a position closed.
  @Test func anUnfilledEntryIsNotAClose() throws {
    var json = try #require(String(data: fixture("day-events-v1.json"), encoding: .utf8))
    json = json.replacingOccurrences(of: "\"cause\": \"stopped-out\"", with: "\"cause\": \"entry-not-filled\"")
      .replacingOccurrences(of: "\"leg\": \"stop\"", with: "\"leg\": \"entry\"")
    let document = try Wire.decoder().decode(DayEventsV1.self, from: Data(json.utf8))
    let line = try #require(Board.journal(document, price: { "\($0)" }).first { $0.id == "journal-746" })
    #expect(line.tag == String(localized: L10n.journalNotFilled))
    #expect(line.text == "ABCD · " + String(localized: L10n.exitEntryNotFilled))
  }

  /// The operator's own pause begins and ends as a pause; every other fence is a block, then lifted.
  @Test(arguments: ["entry-stop", "unprotected"])
  func aPauseIsNoBlock(subject: String) throws {
    let pause = subject == "entry-stop"
    var json = try #require(String(data: fixture("day-events-v1.json"), encoding: .utf8))
    json = json.replacingOccurrences(of: "\"subject\": \"entry-stop\"", with: "\"subject\": \"\(subject)\"")
    func line(_ json: String) throws -> Board.Event {
      let document = try Wire.decoder().decode(DayEventsV1.self, from: Data(json.utf8))
      return try #require(Board.journal(document, price: { "\($0)" }).first { $0.id == "journal-750" })
    }
    let begun = try line(json)
    #expect(begun.tag == String(localized: pause ? L10n.tagPaused : L10n.tagFence) && begun.tone == .amber)
    let ended = try line(json.replacingOccurrences(of: "\"fence-set\"", with: "\"fence-cleared\""))
    #expect(ended.tag == String(localized: pause ? L10n.tagResumed : L10n.journalFenceCleared) && ended.tone == .green)
  }

  /// The journal shows a tag in plain words ("Stop set"), never the ticker's capitals.
  @Test func tagsReadInPlainWords() throws {
    let byID = Dictionary(uniqueKeysWithValues: try lines().map { ($0.id, $0) })
    #expect(byID["journal-736"]?.plainTag == "Stop set")
    #expect(byID["journal-733"]?.plainTag == "Bought")
  }

  /// An exit reason this app has no words for reads "Other reason", never as the code.
  @Test func anUnknownExitReasonReadsOther() throws {
    var json = try #require(String(data: fixture("day-events-v1.json"), encoding: .utf8))
    json = json.replacingOccurrences(of: "\"cause\": \"stopped-out\"", with: "\"cause\": \"something-new\"")
    let document = try Wire.decoder().decode(DayEventsV1.self, from: Data(json.utf8))
    let line = try #require(Board.journal(document, price: { "\($0)" }).first { $0.id == "journal-746" })
    #expect(line.text == "ABCD 100 @ 4.01" && line.tone == .amber)
    #expect(line.note == String(localized: L10n.reasonOther))
    #expect(Board.journalReason("") == nil)
  }

  /// A sale's exit request, fills and close are one line, with its shares at their average price
  /// and why they were sold.
  @Test func aSaleIsOneLine() throws {
    let stopped = try #require(try lines().first { $0.id == "journal-746" })
    // A stop hit is an ordinary close, never the danger red.
    #expect(stopped.tag == "SOLD" && stopped.text == "ABCD 100 @ 4.01" && stopped.tone == .blue)
    #expect(stopped.note == String(localized: L10n.exitStoppedOut))
    #expect(try !lines().contains { $0.id == "journal-745" })
    let sold = try Self.journal("""
      {"seq": 1, "at": "2026-11-16T15:00:00.000Z", "kind": "exit-requested", "symbol": "NVRA", "cause": "closed", \(Self.none)},
      {"seq": 2, "at": "2026-11-16T15:00:01.000Z", "kind": "filled", "symbol": "NVRA", "leg": "exit", "quantity": "30",
       "price": "22.70", "stop_price": null, "subject": null, "cause": null},
      {"seq": 3, "at": "2026-11-16T15:00:02.000Z", "kind": "filled", "symbol": "NVRA", "leg": "exit", "quantity": "10",
       "price": "22.90", "stop_price": null, "subject": null, "cause": null},
      {"seq": 4, "at": "2026-11-16T15:00:02.000Z", "kind": "trade-closed", "symbol": "NVRA", "cause": "closed", \(Self.none)}
      """)
    #expect(sold.map(\.id) == ["journal-4"])
    #expect(sold.first?.text == "NVRA 40 @ 22.75" && sold.first?.note == nil && sold.first?.tone == .blue)
    // Close all is the operator's own sale: nothing to explain. The bot's own forced one is.
    #expect(Board.saleNote("operator-flatten") == nil)
    #expect(Board.saleNote("operator-emergency") == nil)
    #expect(Board.saleNote("session-flatten") != nil)
  }

  /// A sale still under way, or closed without a recorded fill, keeps each of its rows.
  @Test func anUnfinishedSaleKeepsItsRows() throws {
    let request = """
      {"seq": 1, "at": "2026-11-16T15:00:00.000Z", "kind": "exit-requested", "symbol": "NVRA", "cause": "closed", \(Self.none)}
      """
    #expect(try Self.journal(request).map(\.id) == ["journal-1"])
    let closed = """
      {"seq": 2, "at": "2026-11-16T15:00:02.000Z", "kind": "trade-closed", "symbol": "NVRA", "cause": "closed", \(Self.none)}
      """
    #expect(try Self.journal("\(request),\(closed)").map(\.id) == ["journal-2", "journal-1"])
  }

  /// A sale says what its own trade made; without that trade no result.
  @Test func aSaleSaysItsTradesResult() throws {
    let trade = try #require(try Wire.decoder().decode(DayV1.self, from: fixture("day-v1.json")).trades.first)
    let result = Board.SaleResult(trade)
    func line(_ symbol: String, after seconds: TimeInterval) -> Board.Event {
      Board.Event(id: "", time: trade.closedAt.date.addingTimeInterval(seconds), tag: "", text: "", tone: .blue, sold: symbol)
    }
    #expect(Board.withResults([line(trade.symbol, after: 1)], [result]).first?.result == trade.resultUsd.value)
    #expect(Board.sales(today: nil, recorded: [trade]).first?.result == trade.resultUsd.value)
    // The live day's sales come from the status, even when it closed no trade.
    #expect(Board.sales(today: [], recorded: [trade]).isEmpty)
    #expect(Board.sales(today: nil, recorded: nil).isEmpty)
    #expect(Board.withResults([line(trade.symbol, after: 60)], [result]).first?.result == nil)
    #expect(Board.withResults([line("OTHER", after: 0)], [result]).first?.result == nil)
  }

  /// The fields an event without an order leaves empty.
  static let none = #""leg": null, "quantity": null, "price": null, "stop_price": null, "subject": null"#

  static func journal(_ events: String) throws -> [Board.Event] {
    let json = #"{"day": "2026-11-16", "cause": null, "api_version": 1, "events": [\#(events)]}"#
    return Board.journal(try Wire.decoder().decode(DayEventsV1.self, from: Data(json.utf8)), price: { "\($0)" })
  }

  @Test func anUnknownKindIsLeftOut() throws {
    var json = try #require(String(data: fixture("day-events-v1.json"), encoding: .utf8))
    json = json.replacingOccurrences(of: "\"bot-started\"", with: "\"something-new\"")
    let document = try Wire.decoder().decode(DayEventsV1.self, from: Data(json.utf8))
    #expect(Board.journal(document, price: { "\($0)" }).count == 7)
  }
}
