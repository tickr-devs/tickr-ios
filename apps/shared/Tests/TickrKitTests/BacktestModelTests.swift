import Foundation
import Testing
@testable import TickrKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A bot that keeps sets of rules and finishes a run after a number of reads.
private actor PretendBot: APITransport {
  struct State {
    var sets: [[String: Any]] = []
    var asked: [String] = []
    /// Reads of a run answered "still running" before it is done.
    var readsToGo = 0
    var refuse: String?
    var saves = 0
  }
  private var state: State

  init() throws {
    let sets = try Self.json("backtest-v1.json")["sets"] as? [[String: Any]] ?? []
    state = State(sets: sets)
  }

  static func json(_ name: String) throws -> [String: Any] {
    try #require(try JSONSerialization.jsonObject(with: fixture(name)) as? [String: Any])
  }

  var asked: [String] { state.asked }
  var titles: [String] { state.sets.compactMap { $0["title"] as? String } }
  func refuse(_ path: String?) { state.refuse = path }
  func runs(for reads: Int) { state.readsToGo = reads }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url), method = request.httpMethod ?? "GET"
    let body = try request.httpBody.map { try JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]
    let query = url.query.map { "?" + $0 } ?? ""
    state.asked.append("\(method) \(url.path)\(query)")
    let (status, data) = state.refuse == url.path
      ? (409, try JSONSerialization.data(withJSONObject: ["error": "simulation_refused", "cause": "no", "api_version": 1]))
      : try Self.answer(method, url, body, &state)
    return (data, try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
      headerFields: ["Content-Type": "application/json"])))
  }

  private static func answer(
    _ method: String, _ url: URL, _ body: [String: Any], _ state: inout State
  ) throws -> (Int, Data) {
    var found: [String: Any]
    var status = 200
    switch url.path {
    case "/backtest/run":
      if method == "POST" { status = 202 }
      let running = state.readsToGo > 0
      if running { state.readsToGo -= 1 }
      found = try json(running ? "backtest-run-v1.running.json" : "backtest-run-v1.json")
    case "/backtest/trades": found = try json("backtest-trades-v1.json")
    case "/backtest/day": found = try json("backtest-day-v1.json")
    case "/backtest/stock": found = try json("backtest-stock-v1.json")
    default:
      if url.path == "/backtest/sets" {
        if method == "DELETE" {
          let id = url.query?.split(separator: "=").last.map(String.init)
          state.sets.removeAll { $0["id"] as? String == id }
        } else {
          state.saves += 1
          let id = body["id"] as? String ?? "new\(state.saves)"
          state.sets.removeAll { $0["id"] as? String == id }
          state.sets.append(["id": id, "title": body["title"] ?? "", "about": body["about"] ?? "", "built_in": false,
            "from_ai": body["from_ai"] ?? false, "rules": body["rules"] ?? [],
            "saved_at": "2024-01-06T00:00:0\(state.saves).000Z"])
        }
      }
      found = try json("backtest-v1.json")
      found["sets"] = state.sets
    }
    return (status, try JSONSerialization.data(withJSONObject: found))
  }
}

@MainActor
@Suite("Backtest model")
struct BacktestModelTests {
  private let bot: PretendBot
  private let model = BacktestModel(width: .narrow, pause: { _ in await Task.yield() })
  private let url: URL

  init() throws {
    bot = try PretendBot()
    url = try #require(URL(string: "http://127.0.0.1:8766"))
  }

  private func open() async {
    let bot = bot, url = url
    await model.open(url) { APIClient(baseURL: url, transport: bot) }
  }

  /// Waits for work the model does on its own.
  private func until(_ done: () async -> Bool) async throws {
    for _ in 0..<2_000 {
      if await done() { return }
      try await Task.sleep(for: .milliseconds(1))
    }
    Issue.record("not done in time")
  }

  private func rise() throws -> BacktestLimitV1 { try #require(model.catalog?.limits.first) }

  private func raise() throws {
    let limit = try rise()
    model.change(try #require(model.rules).stepped(limit, by: 1, limits: model.catalog?.limits ?? []))
  }

  @Test func openingCalculatesTheFirstSetAndShowsItsBestStock() async throws {
    await bot.runs(for: 3)
    await open()
    try await until { model.run?.state == .done && model.chart != nil }
    #expect(model.setID == "bot" && model.days.map(\.text) == ["2024-01-04", "2024-01-05"])
    #expect(model.day?.text == "2024-01-05" && model.symbol == "ABCD")
    #expect(model.listed.map(\.symbol) == ["ABCD", "EFGH"] && model.count(.losers) == 1)
    let asked = await bot.asked
    #expect(asked.filter { $0.hasPrefix("GET /backtest/run?") }.count >= 2)
  }

  @Test func changingABuiltInSetMakesOneCopy() async throws {
    await open()
    try await until { model.run?.state == .done }
    try raise()
    #expect(model.before != nil)
    try raise()
    try await until { !model.unsaved && model.run?.state == .done }
    #expect(model.set?.builtIn == false && model.copied == model.set?.title)
    #expect(try model.rules?.value(rise()) == "20" && model.set?.rules == model.rules?.rules)
    try raise()
    try await until { !model.unsaved && model.run?.state == .done }
    let titles = await bot.titles
    #expect(titles.filter { $0.hasPrefix("Bot now") }.count == 2)
  }

  @Test func aRefusedChangeShowsTheSetAsTheBotHasIt() async throws {
    await open()
    try await until { model.run?.state == .done }
    await bot.refuse("/backtest/sets")
    try raise()
    let limit = try rise()
    try await until { model.rules?.value(limit) == "10" }
    #expect(model.setID == "bot" && model.saveFailure != nil && !model.unsaved)
  }

  @Test func anotherSetWaitsForTheChangeToBeSaved() async throws {
    await open()
    try await until { model.run?.state == .done }
    try raise()
    model.choose(set: "calm_trend")
    try await until { model.setID == "calm_trend" }
    let titles = await bot.titles
    #expect(!model.unsaved && titles.contains { $0.hasPrefix("Bot now ·") })
  }

  @Test func aCopyIsNamedRenamedAndDeleted() async throws {
    await open()
    try await until { model.run?.state == .done }
    #expect(await model.copy())
    #expect(await model.rename("Morning"))
    #expect(model.set?.title == "Morning")
    await model.delete()
    let titles = await bot.titles
    #expect(model.setID == "bot" && !titles.contains("Morning"))
  }

  @Test func theResultReadsItsTradesAndEveryOtherSet() async throws {
    await open()
    try await until { model.run?.state == .done }
    model.part = .result
    // Five sets have rules; the chosen one is not compared with itself.
    try await until { model.trades != nil && model.compared.count == 4 }
    model.list(.worst)
    try await until { await bot.asked.contains { $0.contains("order=worst&limit=8") } }
    model.listAllTrades()
    try await until { await bot.asked.contains { $0.contains("order=worst&limit=500") } }
  }

  @Test func aTradeOfTheResultOpensItsDay() async throws {
    await open()
    try await until { model.run?.state == .done && model.chart != nil }
    model.part = .result
    try await until { model.trades != nil }
    let trade = try #require(model.trades?.trades.first)
    model.open(trade)
    #expect(model.part == .day && model.day == trade.day && model.symbol == trade.symbol)
    try await until { model.chart?.chosen?.boughtAt == trade.boughtAt }
  }

  @Test func aRunThatIsRefusedStillShowsTheDay() async throws {
    await bot.refuse("/backtest/run")
    await open()
    try await until { model.runFailure != nil && model.stocks != nil }
    #expect(model.run == nil && !model.starting)
  }
}
