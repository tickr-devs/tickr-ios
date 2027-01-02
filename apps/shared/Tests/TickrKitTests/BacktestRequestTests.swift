import Foundation
import Synchronization
import Testing
@testable import TickrKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Answers every request with one fixture and keeps what was asked.
private final class BacktestTransport: APITransport {
  let asked = Mutex<[URLRequest]>([])
  let status: Int
  let answer: Data

  init(_ name: String, status: Int = 200) throws {
    self.status = status
    answer = try fixture(name)
  }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    asked.withLock { $0.append(request) }
    let url = try #require(request.url)
    return (answer, try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
      headerFields: ["Content-Type": "application/json"])))
  }
}

@Suite("Backtest requests")
struct BacktestRequestTests {
  private let first: WireDate
  private let last: WireDate
  private let rules = [BacktestRuleV1(group: .entry, rule: "rise_percent", value: "10"),
    BacktestRuleV1(group: .money, rule: "positions", value: "5")]
  private let wired = [["group": "entry", "rule": "rise_percent", "value": "10"],
    ["group": "money", "rule": "positions", "value": "5"]]

  init() throws {
    first = try WireDate("2024-01-04")
    last = try WireDate("2024-01-05")
  }

  /// What `call` asked: the method, the address and the body.
  private func asked(
    _ name: String, status: Int = 200, _ call: (APIClient) async throws -> Void
  ) async throws -> (route: String, body: [String: Any]) {
    let transport = try BacktestTransport(name, status: status)
    try await call(APIClient(baseURL: try #require(URL(string: "http://127.0.0.1:8766")), transport: transport))
    let request = try #require(transport.asked.withLock { $0.first })
    let url = try #require(request.url)
    let query = url.query.map { "?" + $0 } ?? ""
    let body = try request.httpBody.map { try JSONSerialization.jsonObject(with: $0) } as? [String: Any]
    return ("\(request.httpMethod ?? "") \(url.path)\(query)", body ?? [:])
  }

  @Test func whatCanBeTriedIsRead() async throws {
    let read = try await asked("backtest-v1.json") {
      let backtest = try await $0.backtest()
      #expect(!backtest.sets.isEmpty)
    }
    #expect(read.route == "GET /backtest" && read.body.isEmpty)
  }

  @Test func aRunIsStartedReadAndEnded() async throws {
    let start = try await asked("backtest-run-v1.running.json", status: 202) {
      let run = try await $0.startBacktest(rules, from: first, to: last)
      #expect(run.state == .running)
    }
    #expect(start.route == "POST /backtest/run")
    #expect(start.body["rules"] as? [[String: String]] == wired)
    #expect(start.body["from"] as? String == "2024-01-04" && start.body["to"] as? String == "2024-01-05")
    let read = try await asked("backtest-run-v1.json") {
      _ = try await $0.backtestRun(key: "abc", from: first, to: last)
    }
    #expect(read.route == "GET /backtest/run?key=abc&from=2024-01-04&to=2024-01-05")
    let end = try await asked("backtest-run-v1.json") {
      _ = try await $0.cancelBacktest(key: "abc", from: first, to: last)
    }
    #expect(end.route == "DELETE /backtest/run?key=abc&from=2024-01-04&to=2024-01-05")
  }

  @Test func tradesADayAndAStock() async throws {
    let trades = try await asked("backtest-trades-v1.json") {
      _ = try await $0.backtestTrades(key: "abc", from: first, to: last, order: .worst, limit: 20)
    }
    #expect(trades.route
      == "GET /backtest/trades?key=abc&from=2024-01-04&to=2024-01-05&order=worst&limit=20")
    let day = try await asked("backtest-day-v1.json") { _ = try await $0.backtestDay(first, key: nil) }
    #expect(day.route == "GET /backtest/day?day=2024-01-04")
    let played = try await asked("backtest-day-v1.json") { _ = try await $0.backtestDay(first, key: "abc") }
    #expect(played.route == "GET /backtest/day?day=2024-01-04&key=abc")
    let stock = try await asked("backtest-stock-v1.json") {
      _ = try await $0.backtestStock("ABCD", day: first, key: "abc")
    }
    #expect(stock.route == "GET /backtest/stock?symbol=ABCD&day=2024-01-04&key=abc")
    let bare = try await asked("backtest-stock-v1.json") {
      _ = try await $0.backtestStock("ABCD", day: first, key: nil)
    }
    #expect(bare.route == "GET /backtest/stock?symbol=ABCD&day=2024-01-04")
  }

  @Test func aSetIsSavedReplacedAndDeleted() async throws {
    let new = try await asked("backtest-v1.json") {
      _ = try await $0.saveBacktestSet(.init(title: "Mine", about: "Early rises", fromAi: true, rules: rules))
    }
    #expect(new.route == "POST /backtest/sets")
    #expect(new.body["title"] as? String == "Mine" && new.body["from_ai"] as? Bool == true)
    #expect(new.body["about"] as? String == "Early rises")
    #expect(new.body["rules"] as? [[String: String]] == wired)
    #expect(new.body["id"] == nil && new.body["saved_at"] == nil)
    let savedAt = try #require(try saved())
    let over = try await asked("backtest-v1.json") {
      _ = try await $0.saveBacktestSet(.init(title: "Mine", about: "Later rises", fromAi: false, rules: rules,
        replaces: .init(id: "one", savedAt: savedAt)))
    }
    #expect(over.route == "POST /backtest/sets")
    #expect(over.body["about"] as? String == "Later rises" && over.body["from_ai"] as? Bool == false)
    #expect(over.body["rules"] as? [[String: String]] == wired)
    #expect(over.body["id"] as? String == "one" && over.body["saved_at"] as? String == savedAt.text)
    let gone = try await asked("backtest-v1.json") { _ = try await $0.deleteBacktestSet(id: "one") }
    #expect(gone.route == "DELETE /backtest/sets?id=one")
  }

  /// When the fixture's saved set was saved.
  private func saved() throws -> WireTime? {
    let found = try Wire.decoder().decode(BacktestV1.self, from: fixture("backtest-v1.json"))
    return found.sets.compactMap(\.savedAt).first
  }
}
