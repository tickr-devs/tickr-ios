import Foundation
import Testing
@testable import TickrKit

/// What the Backtest screens show when something changes or fails at the wrong moment.
@MainActor
@Suite("Backtest model: changes and failures")
struct BacktestModelFaultTests {
  private static let saved = "3f0c9a1e5b7d4c2a8e6f1b0d9c7a5e3f"
  private let bot: PretendBacktestBot
  private let model = BacktestModel(width: .narrow, pause: { _ in try await Task.sleep(for: .milliseconds(1)) })
  private let url: URL

  init() throws {
    bot = try PretendBacktestBot()
    url = try #require(URL(string: "http://127.0.0.1:8766"))
  }

  private func open(_ other: URL? = nil) async {
    let bot = bot, url = other ?? url
    await model.open(url) { APIClient(baseURL: url, transport: bot) }
  }

  /// Opens the screens on set `id` and waits for everything they show.
  private func opened(on id: String = "bot") async throws {
    await open()
    try await settled()
    model.choose(set: id)
    try await settled()
    #expect(model.setID == id)
  }

  private func settled() async throws { try await until { isSettled } }

  /// The result, the day and the chart are of the rules on screen.
  private var isSettled: Bool {
    guard let run = model.run, let rules = model.rules?.rules, run.state == .done else { return false }
    return !model.unsaved && run.rules == rules && model.stocks?.key == run.key
      && model.chart?.stock.source.key == run.key
  }

  /// Waits for work the model does on its own.
  private func until(_ done: () async -> Bool) async throws {
    for _ in 0..<3_000 {
      if await done() { return }
      try await Task.sleep(for: .milliseconds(1))
    }
    Issue.record("not done in time")
  }

  /// Time in which nothing should happen.
  private func quiet() async throws { try await Task.sleep(for: .milliseconds(60)) }

  private func raise() throws {
    let limit = try #require(model.catalog?.limits.first)
    model.change(try #require(model.rules).stepped(limit, by: 1, limits: model.catalog?.limits ?? []))
  }

  // MARK: The result is of the rules on screen

  @Test func aChangeSavedOnLeavingIsCalculatedOnReturn() async throws {
    try await opened(on: Self.saved)
    let old = try #require(model.run)
    try raise()
    model.leave()
    try await until { !model.unsaved }
    #expect(model.run?.key == old.key)
    await open()
    try await settled()
    #expect(model.run?.key != old.key)
  }

  @Test func aSaveInFlightOnLeavingStartsNothing() async throws {
    try await opened(on: Self.saved)
    await bot.hold("/backtest/sets")
    try raise()
    try await until { await bot.waiting("/backtest/sets") == 1 }
    model.leave()
    let runs = await bot.asked("POST /backtest/run")
    await bot.release("/backtest/sets")
    try await until { !model.unsaved }
    try await quiet()
    #expect(await bot.asked("POST /backtest/run") == runs && model.running == nil)
  }

  @Test func aSetDeletedElsewhereTakesItsResultWithIt() async throws {
    try await opened(on: Self.saved)
    model.leave()
    await bot.drop(Self.saved)
    await open()
    #expect(model.setID == "bot" && model.saveFailure == nil)
    try await settled()
  }

  @Test func aChangeOfASetDeletedElsewhereIsSaidToBeLost() async throws {
    try await opened(on: Self.saved)
    await bot.cut("/backtest/sets")
    try raise()
    try await until { model.saveFailure != nil }
    #expect(model.unsaved)
    model.leave()
    await bot.drop(Self.saved)
    await bot.mend()
    let titles = await bot.titles
    await open()
    #expect(model.setID == "bot" && !model.unsaved && model.saveFailure != nil && model.before == nil)
    try await settled()
    #expect(await bot.titles == titles)
  }

  @Test func otherDaysAreCalculated() async throws {
    try await opened()
    let day = try #require(model.days.first)
    await bot.hold("/backtest/run")
    model.choose(from: day, to: day)
    #expect(model.day == day && model.stocks == nil && model.chart == nil && model.starting)
    await bot.release("/backtest/run")
    try await settled()
    #expect(model.run?.lastDay == day && model.stocks?.day == day)
  }

  @Test func anotherBotStartsWithNothingOfTheFirst() async throws {
    try await opened(on: Self.saved)
    await bot.hold("/backtest/sets")
    try raise()
    try await until { await bot.waiting("/backtest/sets") == 1 }
    await bot.cut("/backtest")
    await open(URL(string: "http://127.0.0.1:8767"))
    #expect(model.catalog == nil && model.stocks == nil && model.chart == nil && model.symbol == nil)
    #expect(model.run == nil && !model.starting && !model.unsaved && model.before == nil && model.saveFailure == nil)
    await bot.release("/backtest/sets")
    await bot.mend()
    await open(URL(string: "http://127.0.0.1:8767"))
    try raise()
    try await settled()
    #expect(model.set?.builtIn == false)
  }

  // MARK: Saves

  @Test func aRefusedSaveKeepsTheSetOnScreen() async throws {
    try await opened(on: Self.saved)
    await bot.refuse("/backtest/sets")
    try raise()
    model.choose(set: "calm_trend")
    try await until { model.saveFailure != nil && !model.unsaved }
    try await quiet()
    #expect(model.setID == Self.saved && model.saveFailure != nil && model.before == nil)
    #expect(model.rules?.rules == model.set?.rules)
    try await settled()
  }

  @Test func aPassingFailureKeepsTheChange() async throws {
    try await opened(on: Self.saved)
    await bot.refuse("/backtest/sets", 503)
    try raise()
    let changed = model.rules
    try await until { model.saveFailure != nil }
    #expect(model.unsaved && model.rules == changed)
    #expect(await !model.rename("Morning") && model.unsaved)
    await bot.mend()
    model.saveAgain()
    try await settled()
    #expect(model.rules == changed && model.set?.rules == changed?.rules)
  }

  @Test(arguments: [nil, 503]) func aCopyOfAChangedBuiltInSetIsOneSet(_ failed: Int?) async throws {
    try await opened()
    let titles = await bot.titles
    if let failed { await bot.refuse("/backtest/sets", failed) }
    try raise()
    let changed = model.rules
    if failed != nil {
      try await until { model.saveFailure != nil }
      await bot.mend()
    }
    #expect(await model.copy())
    try await settled()
    #expect(await bot.titles.count == titles.count + 1)
    #expect(model.set?.builtIn == false && model.rules == changed)
  }

  @Test func aRefusedChangeIsTakenBackWithoutALink() async throws {
    try await opened(on: Self.saved)
    await bot.refuse("/backtest/sets")
    await bot.cut("/backtest")
    try raise()
    try await until { !model.unsaved }
    #expect(model.rules?.rules == model.set?.rules && model.saveFailure != nil)
  }

  @Test func aChangeNeverGoesOverAnotherDevices() async throws {
    try await opened(on: Self.saved)
    await bot.cut("/backtest/sets")
    try raise()
    try await until { model.saveFailure != nil }
    model.leave()
    await bot.change(Self.saved, to: "calm_trend")
    await bot.mend()
    await open()
    try await until { !model.unsaved }
    let calm = model.sets.first { $0.id == "calm_trend" }?.rules
    #expect(model.rules?.rules == calm && model.saveFailure != nil)
    try await settled()
  }

  @Test(arguments: ["rename", "copy"])
  func aChangeDuringAnotherWriteIsKept(_ write: String) async throws {
    try await opened(on: Self.saved)
    await bot.hold("/backtest/sets")
    async let done = write == "rename" ? model.rename("Morning") : model.copy()
    try await until { await bot.waiting("/backtest/sets") == 1 }
    try raise()
    let changed = model.rules?.rules
    try await quiet()
    #expect(await bot.waiting("/backtest/sets") == 1)
    await bot.release("/backtest/sets")
    #expect(await done)
    try await settled()
    let kept = model.sets.first { $0.id == Self.saved }
    #expect(kept?.rules == changed && model.saveFailure == nil)
    #expect(write == "rename" ? kept?.title == "Morning" : model.setID != Self.saved)
  }
}

// MARK: The day, the stock and the result

extension BacktestModelFaultTests {
  @Test func anotherDayNeverStandsUnderTheOldChart() async throws {
    try await opened()
    await bot.refuse("/backtest/day")
    model.choose(day: try #require(model.days.first))
    #expect(model.stocks == nil && model.chart == nil && model.symbol == nil)
    try await until { model.stocksFailure != nil }
    #expect(model.chart == nil)
    model.leave()
    await bot.mend()
    await open()
    try await settled()
  }

  @Test func anotherDayIsReadWhileAChangeIsNotSaved() async throws {
    try await opened(on: Self.saved)
    await bot.refuse("/backtest/sets", 503)
    try raise()
    try await until { model.saveFailure != nil }
    let day = try #require(model.days.first)
    #expect(day != model.day)
    model.choose(from: day, to: day)
    try await until { model.stocks?.day == day && model.chart != nil }
    #expect(model.unsaved)
  }

  @Test func aSlowDayIsNotAskedAgainByEachPoll() async throws {
    try await opened()
    let day = try #require(model.days.first)
    model.choose(day: day)
    try await settled()
    await bot.hold("/backtest/day")
    await bot.run(for: 20, withDays: true)
    let polls = await bot.asked("GET /backtest/run")
    model.choose(set: "calm_trend")
    try await until { await bot.asked("GET /backtest/run") > polls + 10 }
    #expect(await bot.waiting("/backtest/day") == 1)
    await bot.release("/backtest/day")
    try await settled()
  }

  @Test func theOldRulesDayGoesWhenTheLinkFails() async throws {
    try await opened(on: Self.saved)
    await bot.cut("/backtest/day")
    try raise()
    try await until { model.stocks == nil && model.run?.state == .done }
    await bot.mend()
    try await settled()
  }

  @Test func aSecondTradeOfTheSameStockIsChosen() async throws {
    await bot.tradeTwice()
    try await opened()
    model.choose(day: try #require(model.days.first))
    try await settled()
    let second = try #require(model.chart?.trades.last)
    #expect(model.chart?.chosen != second)
    let trade = try #require(model.chart?.stock.source.trades.last)
    model.open(trade)
    try await until { model.chart?.chosen == second }
    #expect(model.opening == nil)
  }

  // MARK: The result

  @Test func refusedTradesAreSaid() async throws {
    try await opened()
    await bot.refuse("/backtest/trades")
    model.part = .result
    try await until { model.tradesFailure != nil }
    #expect(model.trades == nil && model.run?.state == .done && model.runFailure == nil)
    await bot.mend()
    model.list(.worst)
    try await until { model.trades?.order == .worst }
    #expect(model.tradesFailure == nil)
  }

  @Test func tradesAreReadAgainAfterTheLink() async throws {
    try await opened()
    model.part = .result
    try await until { model.trades != nil }
    await bot.cut("/backtest/trades")
    model.list(.worst)
    try await quiet()
    #expect(model.trades == nil && model.tradesFailure == nil)
    await bot.mend()
    try await until { model.trades?.order == .worst }
  }

  @Test func lateTradesOfOtherRulesAreDropped() async throws {
    try await opened()
    await bot.hold("/backtest/trades")
    model.part = .result
    try await until { await bot.waiting("/backtest/trades") == 1 }
    model.choose(set: "calm_trend")
    try await until { await bot.waiting("/backtest/trades") == 2 }
    await bot.release("/backtest/trades")
    try await until { model.trades != nil }
    try await quiet()
    #expect(model.trades?.key == model.run?.key)
  }

  @Test func oneRefusedSetLeavesOnlyItsOwnRowEmpty() async throws {
    try await opened()
    try await bot.refuseRun(of: "opening_range")
    await bot.hold("/backtest/trades")
    model.part = .result
    await bot.run(for: 1)
    try await until { model.compared.count == 3 }
    #expect(model.compared["opening_range"] == nil && model.runFailure == nil && model.run?.state == .done)
    await bot.release("/backtest/trades")
  }

  @Test func aSetChangedElsewhereLosesItsFigure() async throws {
    try await opened()
    model.part = .result
    try await until { model.compared.count == 4 }
    let old = model.compared[Self.saved]?.key
    model.leave()
    await bot.change(Self.saved, to: "calm_trend")
    await open()
    try await until { model.compared.count == 4 }
    #expect(old != nil && model.compared[Self.saved]?.key != old)
  }

  // MARK: The trading day, and words

  @Test func itWaitsOnlyUntilTheTimeHasPassed() async throws {
    await bot.wait(until: "2024-01-08T01:00:00.000Z")
    try await opened()
    let end = try #require(model.catalog?.availableAt?.date)
    #expect(model.waitsUntil(now: end.addingTimeInterval(-1)) == end && model.waitsUntil(now: end) == nil)
  }

  @Test func aCauseNewerThanTheAppReadsAsOther() {
    #expect(String(localized: BacktestText.name(BacktestExit.other)) == "Other reason")
    #expect(String(localized: BacktestText.name(BacktestRefusal.other)) == "Other reason")
    #expect(String(localized: BacktestText.why(BacktestRefusal.other, at: "09:45")).contains("does not know yet"))
  }
}
