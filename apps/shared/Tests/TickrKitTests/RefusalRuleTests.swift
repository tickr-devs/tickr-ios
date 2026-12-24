import Foundation
import Testing
@testable import TickrKit

@Suite("Refused entries: whose rule, its value and its count")
struct RefusalRuleTests {
  func refused(_ minute: Int, _ symbol: String, _ code: String, _ params: [String: String] = [:]) throws -> SkippedSignalV1 {
    let values = params.map { "\"\($0)\": \"\($1)\"" }.joined(separator: ", ")
    let json = """
      {"at": "2026-11-13T16:\(minute):00.000Z", "symbol": "\(symbol)",
       "strategy": {"name": "price-action", "version": "3"}, "admission": "refused", "refusal_cause": null,
       "refusal": {"code": "\(code)", "message": "raw text", "since": null, "until": null, "params": {\(values)}},
       "entry_price": null, "stop_price": null, "checks": [],
       "prices_after": [], "prices_after_cause": "none",
       "what_if": {"result_gross_usd": null, "result_r": null, "exit_reason": null, "cause": "none"}}
      """
    return try Wire.decoder().decode(SkippedSignalV1.self, from: Data(json.utf8))
  }

  func only(_ signals: [SkippedSignalV1]) throws -> RefusalCount {
    let counts = RefusalCount.make(signals)
    #expect(counts.count == 1)
    return try #require(counts.first)
  }

  @Test("A limit of Trading rules is the person's; every other rule the bot's; a pause is nobody's")
  func owner() {
    let yours: Set<RefusalCode> = [
      .positionLimit, .notionalOverCap, .plannedLossOver, .dailyCeiling, .weeklyCeiling, .stopOutStreak,
    ]
    for code in RefusalCode.allCases {
      #expect(code.owner == (code == .entryStop ? nil : yours.contains(code) ? .you : .bot), "\(code)")
    }
    #expect(RefusalCause("NEWER_CAUSE: x").owner == nil)
    #expect(RefusalCause("QUOTE_STALE: x").owner == .bot)
    #expect(RuleOwner.you.title.key == "kit.refusedRule.yours")
    #expect(RuleOwner.bot.title.key == "kit.refusedRule.bot")
  }

  @Test("A count says the limit and the farthest value past it, compared as numbers", arguments: [
    ("SPREAD_TOO_WIDE", "spread", "limit", ["3.1", "12", "9.5"], "2", "2%", "12%"),
    ("QUOTE_STALE", "age", "limit", ["8.4", "10.1", "9"], "5", "5\u{00A0}s", "10.1\u{00A0}s"),
    ("BROKER_READ_STALE", "age", "limit", ["31.0", "100.2", "40"], "30", "30\u{00A0}s", "100.2\u{00A0}s"),
    ("PLANNED_LOSS_OVER_LIMIT", "planned_loss", "limit", ["60", "150", "70"], "50", "$50", "$150"),
  ])
  func farthest(code: String, value: String, limit: String, seen: [String], at: String, says: String, worst: String) throws {
    let count = try only(seen.map { try refused(20, "MNOP", code, [value: $0, limit: at]) })
    #expect(count.value(today: true) == "Limit \(says), up to \(worst) today")
    #expect(count.value(today: false) == "Limit \(says), up to \(worst)")
  }

  @Test("The position's cap is called a cap")
  func cap() throws {
    let count = try only([try refused(20, "KLMN", "NOTIONAL_OVER_CAP", ["notional": "1240", "cap": "1000"])])
    #expect(count.value(today: true) == "Cap $1,000, up to $1,240 today")
    #expect(count.value(today: false) == "Cap $1,000, up to $1,240")
  }

  @Test("A count's limit is the latest refusal's: it may have changed during the day")
  func latestLimit() throws {
    let count = try only([
      try refused(20, "KLMN", "NOTIONAL_OVER_CAP", ["notional": "1240", "cap": "1000"]),
      try refused(21, "KLMN", "NOTIONAL_OVER_CAP", ["notional": "2600", "cap": "2500"]),
    ])
    #expect(count.value(today: false) == "Cap $2,500, up to $2,600")
  }

  @Test("A rule that says the same of any symbol says it in its count; one about a symbol does not")
  func sentences() throws {
    let slots = try only([try refused(20, "WXYZ", "POSITION_LIMIT_REACHED", ["open": "20", "limit": "20"])])
    #expect(slots.value(today: true) == "20 open, limit 20")
    #expect(slots.value(today: true) == slots.cause?.phrase)
    let cooldown = try only([try refused(20, "WXYZ", "SYMBOL_COOLDOWN", ["symbol": "WXYZ", "until": "11:56"])])
    #expect(cooldown.cause?.phrase != nil)
    #expect(cooldown.value(today: true) == nil)
  }

  @Test("Without the bot's values, or for a cause the app does not know, a count has no value")
  func noValue() throws {
    #expect(try only([try refused(20, "MNOP", "SPREAD_TOO_WIDE")]).value(today: true) == nil)
    #expect(try only([try refused(20, "MNOP", "SPREAD_TOO_WIDE", ["limit": "2"])]).value(today: true) == nil)
    #expect(try only([try refused(20, "MNOP", "SPREAD_TOO_WIDE", ["spread": "3"])]).value(today: true) == nil)
    #expect(try only([try refused(20, "MNOP", "NEWER_CAUSE", ["limit": "2"])]).value(today: true) == nil)
  }

  @Test("The symbols a rule refused: the most often first, ties by name, each with its times")
  func symbols() throws {
    let count = try only([
      try refused(20, "WXYZ", "QUOTE_MISSING"), try refused(21, "QRST", "QUOTE_MISSING"),
      try refused(22, "EFGH", "QUOTE_MISSING"), try refused(23, "WXYZ", "QUOTE_MISSING"),
    ])
    #expect(count.symbols.map(\.symbol) == ["WXYZ", "EFGH", "QRST"])
    #expect(count.symbols.map(\.count) == [2, 1, 1])
    #expect(count.symbols.map(\.times) == ["11:20\u{2013}11:23", "11:22", "11:21"])
    #expect(String(localized: count.symbols[0].repeats) == "×2")
  }

  @Test("The day's tally counts every refused entry and the rules behind them; none without one")
  func tally() throws {
    let tally = try #require(RefusalCount.tally([
      try refused(20, "WXYZ", "QUOTE_MISSING"), try refused(21, "QRST", "QUOTE_MISSING"),
      try refused(22, "WXYZ", "SPREAD_TOO_WIDE"),
    ]))
    #expect(tally.key == "kit.refusedRule.tally")
    #expect(String(localized: tally).contains("3") && String(localized: tally).contains("2"))
    #expect(RefusalCount.tally([]) == nil)
  }

  @Test("An amount in a sentence is grouped, with its cents only where it has any")
  func amounts() {
    #expect(RefusalReason.notionalOverCap.text(["notional": "1240.5", "cap": "1000.00"]) == "Value $1,240.50, cap $1,000")
    #expect(ReasonParam.amount("-12") == "\u{2212}$12")
    #expect(ReasonParam.amount("0") == "$0")
    #expect(ReasonParam.amount("soon") == nil)
    // What is not a number stays as sent, behind the dollar sign.
    #expect(RefusalReason.notionalOverCap.text(["notional": "soon", "cap": "1000"]) == "Value $soon, cap $1,000")
  }
}
