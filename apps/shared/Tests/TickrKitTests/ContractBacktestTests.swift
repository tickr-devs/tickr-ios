import Foundation
import Testing
@testable import TickrKit

@Suite("Contract: backtest")
struct ContractBacktestTests {
  private func read<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
    try Wire.decoder().decode(T.self, from: fixture(name))
  }

  /// The fixture with `change` made to its top object.
  private func changed(_ name: String, _ change: (inout [String: Any]) -> Void) throws -> Data {
    var object = try #require(JSONSerialization.jsonObject(with: fixture(name)) as? [String: Any])
    change(&object)
    return try JSONSerialization.data(withJSONObject: object)
  }

  @Test func whatCanBeBacktested() throws {
    let found: BacktestV1 = try read("backtest-v1.json")
    #expect(found.days.map(\.day.text) == ["2024-01-04", "2024-01-05"])
    let rise = try #require(found.limits.first)
    #expect(rise.rule == "rise_percent" && rise.unit == .percent && !rise.optional && rise.start == "10")
    let flag = try #require(found.limits.first { $0.unit == .flag })
    #expect(flag.start == nil && flag.optional)
    #expect(found.sets.first?.builtIn == true)
    #expect(found.sets.contains { !$0.builtIn && $0.savedAt != nil })
  }

  @Test func aRunWithItsTotalsAndItsCause() throws {
    let done: BacktestRunV1 = try read("backtest-run-v1.json")
    #expect(done.state == .done && done.daysDone == done.daysTotal)
    #expect(done.summary.buys == done.days.map(\.buys).reduce(0, +))
    #expect(!done.curve.isEmpty && !done.exits.isEmpty)
    let running: BacktestRunV1 = try read("backtest-run-v1.running.json")
    #expect(running.state == .running && running.daysDone < running.daysTotal)
    let failed: BacktestRunV1 = try read("backtest-run-v1.failed.json")
    #expect(failed.state == .failed && failed.cause != nil && !failed.causeCodes.isEmpty)
  }

  @Test func aDayItsTradesAndAStock() throws {
    let day: BacktestDayV1 = try read("backtest-day-v1.json")
    #expect(day.counted && day.stocks.first?.symbol == "ABCD" && day.trades.first?.stops.isEmpty == false)
    #expect(day.stocks[0].marks == [BacktestMarkV1(bought: 13, sold: 23)])
    for stock in day.stocks {
      #expect(stock.marks.allSatisfy { $0.bought <= $0.sold && stock.line.indices.contains($0.sold) })
      #expect(stock.marks.isEmpty == (stock.buys == 0))
    }
    let bare: BacktestDayV1 = try read("backtest-day-v1.no-rules.json")
    #expect(bare.key == nil && !bare.counted && bare.trades.isEmpty)
    let trades: BacktestTradesV1 = try read("backtest-trades-v1.json")
    #expect(trades.order == .best && trades.total >= trades.trades.count)
    let stock: BacktestStockV1 = try read("backtest-stock-v1.json")
    #expect(stock.vwap.count == stock.bars.count && stock.moments.count == stock.trades.count)
    #expect(stock.signals.contains { $0.used && !$0.spans.isEmpty })
    let missed: BacktestStockV1 = try read("backtest-stock-v1.not-bought.json")
    #expect(missed.trades.isEmpty && missed.moments.count == 1)
  }

  @Test func aChatWithTheAI() throws {
    let chat: BacktestAiV1 = try read("backtest-ai-v1.json")
    let (done, working) = (try #require(chat.answers.first), try #require(chat.answers.last))
    #expect(done.state == .done && done.cause != nil && !done.causeCodes.isEmpty)
    #expect(done.proposals.map(\.verdict) == [.loses, .better] && done.proposals.allSatisfy { $0.rules != nil })
    #expect(working.state == .working && working.steps.map(\.step) == [.tryRules] && working.proposals.isEmpty)
  }

  @Test func proposedRulesOutsideTheLimitsStayNull() throws {
    let data = try changed("backtest-ai-v1.json") { object in
      guard var answers = object["answers"] as? [[String: Any]],
        var proposals = answers[0]["proposals"] as? [[String: Any]] else { return }
      proposals[0]["rules"] = NSNull()
      answers[0]["proposals"] = proposals
      answers[0]["rules"] = NSNull()
      object["answers"] = answers
    }
    let answer = try #require(Wire.decoder().decode(BacktestAiV1.self, from: data).answers.first)
    #expect(answer.rules == nil && answer.proposals.map { $0.rules == nil } == [true, false])
    let (original, again) = try roundTrip(BacktestAiV1.self, data)
    #expect(original as? NSDictionary == again as? NSDictionary)
  }

  @Test func aChatWithoutCodesStillReads() throws {
    let data = try changed("backtest-ai-v1.json") { object in
      object["cause_codes"] = nil
      object["answers"] = (object["answers"] as? [[String: Any]])?.map { $0.filter { $0.key != "cause_codes" } }
    }
    let chat = try Wire.decoder().decode(BacktestAiV1.self, from: data)
    #expect(chat.causeCodes.isEmpty && chat.answers.count == 2 && chat.answers.allSatisfy { $0.causeCodes.isEmpty })
  }

  @Test func aChatNewerThanTheAppStillReads() throws {
    let data = try changed("backtest-ai-v1.json") { object in
      guard var answers = object["answers"] as? [[String: Any]], var steps = answers[0]["steps"] as? [[String: Any]],
        var proposals = answers[0]["proposals"] as? [[String: Any]],
        var rules = proposals[0]["rules"] as? [[String: Any]] else { return }
      steps[0]["step"] = "dream"
      rules[0]["group"] = "hedge"
      proposals[0]["rules"] = rules
      proposals[1]["verdict"] = "sideways"
      answers[0]["steps"] = steps
      answers[0]["proposals"] = proposals
      answers[1]["state"] = "paused"
      object["answers"] = answers
    }
    let all: BacktestAiV1 = try read("backtest-ai-v1.json")
    let found = try Wire.decoder().decode(BacktestAiV1.self, from: data)
    #expect(found.answers[0].steps == Array(all.answers[0].steps.dropFirst()))
    #expect(found.answers[0].proposals[0].rules == nil && found.answers[0].proposals[1].verdict == .other)
    #expect(found.answers[1].state == .failed)
  }

  @Test func rulesNewerThanTheAppNeverReadAsFewerRules() throws {
    let data = try changed("backtest-v1.json") { object in
      guard var sets = object["sets"] as? [[String: Any]], var rules = sets[0]["rules"] as? [[String: Any]],
        var limits = object["limits"] as? [[String: Any]] else { return }
      rules[0]["group"] = "hedge"
      sets[0]["rules"] = rules
      limits[0]["unit"] = "lots"
      object["sets"] = sets
      object["limits"] = limits
    }
    let all: BacktestV1 = try read("backtest-v1.json")
    let found = try Wire.decoder().decode(BacktestV1.self, from: data)
    #expect(found.sets[0].rules == nil && found.sets[1].rules == all.sets[1].rules)
    #expect(found.limits == Array(all.limits.dropFirst()))
  }

  @Test func aRunWithoutCodesStillReads() throws {
    let data = try changed("backtest-run-v1.json") { $0["cause_codes"] = nil }
    #expect(try Wire.decoder().decode(BacktestRunV1.self, from: data).causeCodes.isEmpty)
  }

  @Test func wordsNewerThanTheAppKeepTheDocument() throws {
    let data = try changed("backtest-trades-v1.json") { object in
      guard var trades = object["trades"] as? [[String: Any]] else { return }
      trades[0]["exit"] = "sunset"
      object["trades"] = trades
    }
    let found = try Wire.decoder().decode(BacktestTradesV1.self, from: data)
    #expect(found.trades[0].exit == .other)
  }
}
