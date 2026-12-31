import Foundation
import Synchronization
import Testing
import TickrKit
@testable import TickrScreens

/// Picking a past day (calendar, day list, title-bar menu, ⌘[): every part of it is read at once,
/// a day read before shows at once, and the trades are never replaced by the earlier day's, zeros
/// or silence (picking yesterday seemed to do nothing while the day's
/// other reads took a minute, then Not taken and performance came 20-30 s late).
extension AppModelTests {
  /// Days of the fixtures (status-response-v1.json serves 2026-11-16 as today).
  static let tradesDay = "2026-11-16"
  static let emptyDay = "2026-11-13"
  static let unreadDay = "2026-11-12"
  /// How long a pick may take to land against the canned routes, and how often it is looked at.
  static let pickWait: Duration = .seconds(5)
  static let pickPoll: Duration = .milliseconds(10)

  /// The model on today (the fixtures' status), with the days and two recorded day documents.
  static func modelWithDays() async throws -> AppModel {
    let file = { (name: String) in try Data(contentsOf: fixturesDir.appendingPathComponent(name)) }
    let traded = try file("day-v1.json")
    // The day with trades, as a past day: the trades fixture, dated the day before.
    var past = try #require(JSONSerialization.jsonObject(with: traded) as? [String: Any])
    past["day"] = "2026-11-15"
    let pastData = try JSONSerialization.data(withJSONObject: past)
    try RouteProtocol.routes.withLock {
      $0.bodies["/days"] = try file("days-v1.json")
      $0.bodies["/days/\(tradesDay)"] = traded
      $0.bodies["/days/2026-11-15"] = pastData
      $0.bodies["/days/\(emptyDay)"] = try file("day-v1.empty.json")
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    await model.refreshHistory()
    #expect(model.shownDayState == .live)
    return model
  }

  /// Waits until the pick has an outcome (its trades or a cause).
  static func waitForPick(_ model: AppModel) async throws {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: pickWait)
    while model.shownDayState == .loading, clock.now < deadline { try await Task.sleep(for: pickPoll) }
  }

  @Test("The day list is unknown until it was read, never an empty record")
  func dayListUnknownUntilRead() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(model.days.isEmpty && !model.daysRead)
    let read = try await Self.modelWithDays()
    #expect(!read.days.isEmpty && read.daysRead)
  }

  @Test("A day list that was read and is empty is known to be empty")
  func emptyDayListIsKnown() async throws {
    let empty = try Data(contentsOf: fixturesDir.appendingPathComponent("days-v1.empty.json"))
    RouteProtocol.routes.withLock { $0.bodies["/days"] = empty }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshHistory()
    #expect(model.days.isEmpty && model.daysRead)
  }

  @Test("At another address the day list is unknown again, and the old address's failure is gone")
  func dayListUnknownAtAnotherAddress() async throws {
    let model = try await Self.modelWithDays()
    RouteProtocol.routes.withLock { $0.failing = ["/days"] }
    await model.refreshHistory()
    #expect(model.daysRead && model.historyError != nil)
    model.connect(to: try #require(URL(string: "http://localhost:8766")))
    #expect(model.days.isEmpty && !model.daysRead && model.historyError == nil)
  }

  @Test("A new sign-in shows today: a picked day whose read failed never waits for a read nobody starts")
  func signInShowsToday() async throws {
    let model = try await Self.modelWithDays()
    RouteProtocol.routes.withLock { $0.down = true }
    model.selectedDay = try WireDate("2026-11-15")
    try await Self.waitForPick(model)
    guard case .failed = model.shownDayState else {
      Issue.record("not failed: \(model.shownDayState)")
      return
    }
    model.use(signedIn: true)
    #expect(model.shownDayState == .live && model.selectedDay == nil && model.dayError == nil)
  }

  @Test("A day kept from the address before is read again at the new one, never shown from there")
  func keptDaysBelongToTheirAddress() async throws {
    let model = try await Self.modelWithDays()
    model.selectedDay = try WireDate("2026-11-15")
    try await Self.waitForPick(model)
    guard case .loaded = model.shownDayState else {
      Issue.record("not loaded: \(model.shownDayState)")
      return
    }
    model.connect(to: try #require(URL(string: "http://localhost:8766")))
    #expect(model.shownDayState == .live)
    model.selectedDay = try WireDate("2026-11-15")
    #expect(model.shownDayState == .loading)
  }

  @Test("A picked day asks for every part of it: trades, flow, symbols, Not taken, performance")
  func pickedDayReadAtOnce() async throws {
    let model = try await Self.modelWithDays()
    RouteProtocol.routes.withLock { $0.paths = [] }
    model.selectedDay = try WireDate("2026-11-15")
    #expect(model.shownDayState == .loading)
    try await Self.waitForPick(model)
    let parts: Set = ["/days/2026-11-15", "/flow", "/watching", "/symbols", "/movers", "/skipped", "/performance"]
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: Self.pickWait)
    while !parts.isSubset(of: Set(RouteProtocol.routes.withLock { $0.paths })), clock.now < deadline {
      try await Task.sleep(for: Self.pickPoll)
    }
    let paths = RouteProtocol.routes.withLock { $0.paths }
    #expect(parts.isSubset(of: Set(paths)), "not all asked for: \(paths)")
    guard case .loaded(let day) = model.shownDayState else {
      Issue.record("not loaded: \(model.shownDayState)")
      return
    }
    #expect(day.day == (try WireDate("2026-11-15")))
    #expect(model.shownTrades.map(\.symbol) == ["WXYZ", "ABCD"])
  }

  @Test("The journal's sales take their results from the shown day's trades, never from today's")
  func salesOfTheShownDay() async throws {
    let model = try await Self.modelWithDays()
    model.selectedDay = try WireDate("2026-11-15")
    try await Self.waitForPick(model)
    let trade = try #require(model.shownTrades.first { $0.symbol == "ABCD" })
    let sale = Board.Event(id: "sale", time: trade.closedAt.date, tag: "", text: "", tone: .blue, sold: trade.symbol)
    #expect(Board.withResults([sale], model.shownSales).first?.result == trade.resultUsd.value)
    // Today's status holds no trade of that symbol.
    model.selectedDay = nil
    #expect(!model.shownSales.isEmpty)
    #expect(Board.withResults([sale], model.shownSales).first?.result == nil)
  }

  @Test("A past day picked again shows what was read of it at once, then is read again")
  func pastDayPickedAgainShowsAtOnce() async throws {
    let model = try await Self.modelWithDays()
    model.selectedDay = try WireDate("2026-11-15")
    try await Self.waitForPick(model)
    model.selectedDay = try WireDate(Self.emptyDay)
    try await Self.waitForPick(model)
    RouteProtocol.routes.withLock { $0.paths = [] }
    model.selectedDay = try WireDate("2026-11-15")
    guard case .loaded(let day) = model.shownDayState else {
      Issue.record("not shown at once: \(model.shownDayState)")
      return
    }
    #expect(day.day == (try WireDate("2026-11-15")))
    #expect(model.shownTrades.map(\.symbol) == ["WXYZ", "ABCD"])
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: Self.pickWait)
    while !RouteProtocol.routes.withLock({ $0.paths.contains("/days/2026-11-15") }), clock.now < deadline {
      try await Task.sleep(for: Self.pickPoll)
    }
    #expect(RouteProtocol.routes.withLock { $0.paths.contains("/days/2026-11-15") })
  }

  @Test("Another pick drops the earlier day's trades at once, never showing them under the new day")
  func anotherPickDropsTheEarlierDay() async throws {
    let model = try await Self.modelWithDays()
    model.selectedDay = try WireDate("2026-11-15")
    try await Self.waitForPick(model)
    #expect(!model.shownTrades.isEmpty)
    model.selectedDay = try WireDate(Self.emptyDay)
    #expect(model.shownDayState == .loading)
    #expect(model.shownTrades.isEmpty)
    try await Self.waitForPick(model)
    guard case .loaded(let day) = model.shownDayState else {
      Issue.record("not loaded: \(model.shownDayState)")
      return
    }
    // A day without trades is read and empty, not loading and not failed.
    #expect(day.day == (try WireDate(Self.emptyDay)))
    #expect(day.trades.isEmpty)
  }

  @Test("Today before its trades are read is unread, then unread with a cause, never an empty day")
  func todayUnread() async throws {
    let file = { (name: String) in try Data(contentsOf: fixturesDir.appendingPathComponent(name)) }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    // Before the status, whose first answer already reads the day list.
    #expect(model.dayUnread && model.dayUnreadCause == nil)
    await model.refreshStatus()
    try RouteProtocol.routes.withLock {
      $0.bodies["/days"] = try file("days-v1.json")
      $0.bodies["/days/\(Self.tradesDay)"] = nil
    }
    await model.refreshHistory()
    #expect(model.dayUnread && model.dayUnreadCause?.isEmpty == false)
    try RouteProtocol.routes.withLock { $0.bodies["/days/\(Self.tradesDay)"] = try file("day-v1.json") }
    await model.refreshHistory()
    #expect(!model.dayUnread && model.dayUnreadCause == nil)
    #expect(!model.shownTrades.isEmpty)
  }

  @Test("A day that cannot be read is unavailable with its cause; Retry reads it again")
  func unreadableDayHasACause() async throws {
    let model = try await Self.modelWithDays()
    model.selectedDay = try WireDate(Self.unreadDay)
    try await Self.waitForPick(model)
    guard case .failed(let cause) = model.shownDayState else {
      Issue.record("not failed: \(model.shownDayState)")
      return
    }
    #expect(!cause.isEmpty)
    // The day list's own state is untouched: the list still reads as listed.
    #expect(model.historyError == nil)
    RouteProtocol.routes.withLock {
      $0.bodies["/days/\(Self.unreadDay)"] = $0.bodies["/days/\(Self.emptyDay)"].flatMap { data in
        String(data: data, encoding: .utf8)?.replacingOccurrences(of: Self.emptyDay, with: Self.unreadDay)
          .data(using: .utf8)
      }
    }
    model.retryShownDay()
    #expect(model.shownDayState == .loading)
    try await Self.waitForPick(model)
    #expect(model.dayDocument?.day == (try WireDate(Self.unreadDay)))
  }

  @Test("Retry reads the whole day again: its trades and every other part, all at once")
  func retryReadsTheWholeDay() async throws {
    let model = try await Self.modelWithDays()
    model.selectedDay = try WireDate(Self.unreadDay)
    try await Self.waitForPick(model)
    RouteProtocol.routes.withLock { $0.paths = [] }
    model.retryShownDay()
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: Self.pickWait)
    let parts: Set = ["/days/\(Self.unreadDay)", "/flow", "/skipped", "/performance"]
    while !parts.isSubset(of: Set(RouteProtocol.routes.withLock { $0.paths })), clock.now < deadline {
      try await Task.sleep(for: Self.pickPoll)
    }
    // The parts are read concurrently (no order among them): every one is asked for again.
    let paths = RouteProtocol.routes.withLock { $0.paths }
    #expect(parts.isSubset(of: Set(paths)), "not all asked for again: \(paths)")
  }

  @Test("An answer for another day than the one asked is refused with its cause, never shown")
  func otherDaysAnswerRefused() async throws {
    let model = try await Self.modelWithDays()
    RouteProtocol.routes.withLock { $0.bodies["/days/\(Self.unreadDay)"] = $0.bodies["/days/\(Self.emptyDay)"] }
    model.selectedDay = try WireDate(Self.unreadDay)
    try await Self.waitForPick(model)
    guard case .failed(let cause) = model.shownDayState else {
      Issue.record("not failed: \(model.shownDayState)")
      return
    }
    #expect(cause.contains(Self.emptyDay))
    #expect(model.dayDocument == nil)
  }

  @Test("Back to today shows today's live trades, not the picked day's")
  func todayAgain() async throws {
    let model = try await Self.modelWithDays()
    model.selectedDay = try WireDate(Self.emptyDay)
    try await Self.waitForPick(model)
    model.showToday()
    #expect(model.shownDayState == .live)
    #expect(model.dayDocument == nil)
  }

  @Test("A picked day still being read is pending on every Overview card, never shown as zeros")
  func pickedDayPending() async throws {
    let model = try await Self.modelWithDays()
    #expect(!model.dayPending && !model.flowPending)
    model.selectedDay = try WireDate("2026-11-15")
    // Nothing of today stays under the picked day while it is read.
    #expect(model.dayPending && model.flowPending)
    try await Self.waitForPick(model)
    #expect(!model.dayPending)
    #expect(model.shownResult != 0)
  }

  @Test("Today's flow is awaited until the bot answers for it, also while the link is lost, so the chips' place is kept")
  func todaysFlowAwaited() async throws {
    let model = try await Self.modelWithDays()
    let flow = try Data(contentsOf: fixturesDir.appendingPathComponent("flow-v1.json"))
    #expect(model.isLive && model.flowAwaited && !model.flowPending)
    RouteProtocol.routes.withLock { $0.failing = ["/flow"] }
    await model.refreshFlow()
    #expect(model.flowError == nil && model.flowAwaited, "a read lost with the link is no answer")
    RouteProtocol.routes.withLock { $0.failing = [] }
    RouteProtocol.routes.withLock { $0.bodies["/flow"] = nil }
    await model.refreshFlow()
    #expect(model.flowError != nil && !model.flowAwaited, "the bot's own failure is an answer")
    RouteProtocol.routes.withLock { $0.bodies["/flow"] = flow }
    await model.refreshFlow()
    #expect(model.flow != nil && !model.flowAwaited)
  }

  @Test("Back on today, today's cards show what they showed before the pick at once, then read again")
  func todayKeptAcrossAPick() async throws {
    let model = try await Self.modelWithDays()
    RouteProtocol.routes.withLock {
      $0.bodies["/flow"] = try? Data(contentsOf: fixturesDir.appendingPathComponent("flow-v1.json"))
    }
    await model.refreshFlow()
    let todayFlow = try #require(model.flow)
    model.selectedDay = try WireDate("2026-11-15")
    try await Self.waitForPick(model)
    model.showToday()
    // At once, before any read: never empty cards refilling.
    #expect(model.flow == todayFlow)
    RouteProtocol.routes.withLock { $0.bodies["/flow"] = nil }
  }
}

extension AppModelTests {
  @Test("On a recorded day a click on a trade in the event strip marks the line of its close")
  func recordedTradeOpensTheJournalAtItsClose() async throws {
    let model = try await Self.modelWithDays()
    let live = try #require(model.status.flatMap { Board.events($0).first })
    model.selectedDay = try WireDate("2026-11-15")
    try await Self.waitForPick(model)
    let trade = try #require(model.shownTrades.first)
    model.section = .trades
    // An event of the live status is not on this day's strip.
    model.showInJournal(live.id)
    #expect(model.journalFocus == nil && model.section == .trades)
    model.showInJournal(trade.tradeId)
    let event = try #require(model.journalFocus)
    #expect(model.section == .overview && model.journalReveal)
    #expect(event.id == trade.tradeId && event.time == trade.closedAt.date && event.text == trade.symbol)
    #expect(event.tone == Board.exitTone(trade.exitReason, result: trade.resultUsd.value))
  }

  @Test("Risk & balance is of now: a recorded day leaves it, and opening it shows today")
  func riskIsOfToday() async throws {
    #expect(AppSection.shown(live: true) == AppSection.allCases)
    #expect(!AppSection.shown(live: false).contains(.risk))
    let model = try await Self.modelWithDays()
    model.section = .risk
    model.selectedDay = try WireDate(Self.emptyDay)
    #expect(model.section == .overview && !model.isLive)
    model.section = .risk
    #expect(model.isLive && model.section == .risk)
  }

  @Test("The event strip leaves a recorded day without trades, once that day is read")
  func noEmptyEventStrip() async throws {
    let model = try await Self.modelWithDays()
    #expect(model.hasEventStrip)
    model.selectedDay = try WireDate(Self.emptyDay)
    // Still loading: the strip keeps its place.
    #expect(model.shownDayState == .loading && model.hasEventStrip)
    try await Self.waitForPick(model)
    #expect(!model.hasEventStrip)
    model.selectedDay = try WireDate("2026-11-15")
    try await Self.waitForPick(model)
    #expect(model.hasEventStrip)
  }

  @Test("The bot names the parts it has of a day; a day whose parts it does not name has them all")
  func recordedParts() async throws {
    let model = try await Self.modelWithDays()
    #expect(model.isLive && model.recorded(.symbols))
    var list = try #require(
      JSONSerialization.jsonObject(with: Data(contentsOf: fixturesDir.appendingPathComponent("days-v1.json"))) as? [String: Any])
    var days = try #require(list["days"] as? [[String: Any]])
    let named: [String: [String]] = [Self.emptyDay: ["events", "symbols"], Self.unreadDay: []]
    for index in days.indices { days[index]["parts"] = (days[index]["day"] as? String).flatMap { named[$0] } }
    list["days"] = days
    let body = try JSONSerialization.data(withJSONObject: list)
    RouteProtocol.routes.withLock { $0.bodies["/days"] = body }
    await model.refreshHistory()
    model.selectedDay = try WireDate(Self.emptyDay)
    #expect(model.recorded(.events) && model.recorded(.symbols) && !model.recorded(.decisions))
    model.selectedDay = try WireDate(Self.unreadDay)
    #expect(!model.recorded(.events))
    model.selectedDay = try WireDate("2026-11-11")
    #expect(model.recorded(.events) && model.recorded(.decisions))
  }

  @Test("Overview leaves out the card of each part a recorded day lacks, and nothing of today")
  func overviewCardsOfARecordedDay() {
    #expect(OverviewView.hidden(live: true, watched: 0) { _ in false }.isEmpty)
    // Every part is there, or the bot names none: only what is about now goes.
    let ofNow: Set<OverviewView.Slot> = [.positions, .safety]
    #expect(OverviewView.hidden(live: false, watched: nil) { _ in true } == ofNow)
    let cards: [(DayPart, OverviewView.Slot)] = [
      (.screeners, .flow), (.decisions, .watching), (.symbols, .fastMovers), (.events, .journal),
    ]
    for (part, card) in cards {
      #expect(OverviewView.hidden(live: false, watched: nil) { $0 != part } == ofNow.union([card]))
    }
    // Once read, the watched symbols themselves decide.
    #expect(OverviewView.hidden(live: false, watched: 0) { _ in true } == ofNow.union([.watching]))
    #expect(OverviewView.hidden(live: false, watched: 1) { $0 != .decisions } == ofNow)
  }

  @Test("The Lab leaves out today's versions and replay, and without decisions what they explain")
  func labCardsOfARecordedDay() {
    #expect(LabView.hidden(live: true, decisions: false).isEmpty)
    #expect(LabView.hidden(live: false, decisions: true) == [.versions, .replay])
    #expect(LabView.hidden(live: false, decisions: false) == [.versions, .replay, .refusals, .explain])
  }

  @Test("Trades & days leaves out the cards a recorded day has nothing for")
  func tradesCardsOfARecordedDay() {
    #expect(TradesView.hidden(live: true, trades: 0, decisions: false).isEmpty)
    #expect(TradesView.hidden(live: false, trades: 2, decisions: true).isEmpty)
    #expect(TradesView.hidden(live: false, trades: 2, decisions: false) == [.day])
    #expect(TradesView.hidden(live: false, trades: 0, decisions: true) == [.side])
    #expect(TradesView.hidden(live: false, trades: 0, decisions: false) == [.side, .day])
  }

  @Test("A recorded day's rows never take a live price")
  func noLivePriceOfARecordedDay() async throws {
    let model = try await Self.modelWithDays()
    model.selectedDay = try WireDate(Self.emptyDay)
    #expect(model.shownPrice("ABCD") == nil)
    #expect(model.shownSummary?.day.text == Self.emptyDay)
  }
}
