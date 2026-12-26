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

  /// A rule's code, the name of its value, the values refused, its limit, and what its count says.
  struct Span {
    let code: String
    let value: String
    let seen: [String]
    let limit: String
    let says: String
  }

  @Test("A count says the limit and the farthest value past it, compared as numbers", arguments: [
    Span(code: "SPREAD_TOO_WIDE", value: "spread", seen: ["3.1", "12", "9.5"], limit: "2",
      says: "Limit 2%, up to 12%"),
    Span(code: "QUOTE_STALE", value: "age", seen: ["8.4", "10.1", "9"], limit: "5",
      says: "Limit 5\u{00A0}s, up to 10.1\u{00A0}s"),
    Span(code: "BROKER_READ_STALE", value: "age", seen: ["31.0", "100.2", "40"], limit: "30",
      says: "Limit 30\u{00A0}s, up to 100.2\u{00A0}s"),
    Span(code: "PLANNED_LOSS_OVER_LIMIT", value: "planned_loss", seen: ["60", "150", "70"], limit: "50",
      says: "Limit $50, up to $150"),
  ])
  func farthest(_ span: Span) throws {
    let count = try only(span.seen.map { try refused(20, "MNOP", span.code, [span.value: $0, "limit": span.limit]) })
    #expect(count.value(today: true) == span.says + " today")
    #expect(count.value(today: false) == span.says)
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

  @Test("A refusal with an end says when entries may resume, once")
  func end() throws {
    func value(_ code: String, _ params: String = "", since: String = "null") throws -> String? {
      let refusal = try Wire.decoder().decode(RefusalV1.self, from: Data("""
        {"code": "\(code)", "message": "m", "params": {\(params)}, "since": \(since), "until": "2026-11-13T15:30:00.000Z"}
        """.utf8))
      return RefusalCause(code + RefusalCause.separator + refusal.message, refusal: refusal).value
    }
    #expect(try value("QUOTE_MISSING") == "until 10:30")
    #expect(RefusalCause("QUOTE_MISSING: m").value == nil)
    #expect(try value("POSITION_LIMIT_REACHED", #""open": "20", "limit": "20""#) == "20 open, limit 20 · until 10:30")
    // A sentence that names the end says it once; one that cannot be written leaves it to "until".
    let sentence = try #require(try value("SYMBOL_COOLDOWN", #""symbol": "WXYZ", "until": "10:30""#))
    #expect(sentence.contains("WXYZ") && !sentence.contains("until 10:30"))
    #expect(try value("SYMBOL_COOLDOWN", #""until": "10:30""#) == "until 10:30")
    #expect(try value("SYMBOL_COOLDOWN", since: "\"2026-11-13T15:00:00.000Z\"") == "loss at 10:00 · no entry before 10:30")
  }

  @Test("Without the bot's values, or for a cause the app does not know, a count has no value")
  func noValue() throws {
    #expect(try only([try refused(20, "MNOP", "SPREAD_TOO_WIDE")]).value(today: true) == nil)
    #expect(try only([try refused(20, "MNOP", "SPREAD_TOO_WIDE", ["limit": "2"])]).value(today: true) == nil)
    #expect(try only([try refused(20, "MNOP", "SPREAD_TOO_WIDE", ["spread": "3"])]).value(today: true) == nil)
    #expect(try only([try refused(20, "MNOP", "NEWER_CAUSE", ["limit": "2"])]).value(today: true) == nil)
  }

  @Test("A limit or a value that is not a number gives a count no value", arguments: [
    ("SPREAD_TOO_WIDE", "spread"), ("QUOTE_STALE", "age"), ("PLANNED_LOSS_OVER_LIMIT", "planned_loss"),
  ])
  func notNumbers(code: String, name: String) throws {
    #expect(try only([try refused(20, "MNOP", code, [name: "60", "limit": "50"])]).value(today: true) != nil)
    for bad in ["abc", "5x", "1E+3", ""] {
      #expect(try only([try refused(20, "MNOP", code, [name: "60", "limit": bad])]).value(today: true) == nil, "\(bad)")
      #expect(try only([try refused(20, "MNOP", code, [name: bad, "limit": "50"])]).value(today: true) == nil, "\(bad)")
    }
  }

  @Test("The symbols a rule refused: the most often first, ties by name, each with its times")
  func symbols() throws {
    let count = try only([
      try refused(20, "WXYZ", "QUOTE_MISSING"), try refused(21, "QRST", "QUOTE_MISSING"),
      try refused(22, "EFGH", "QUOTE_MISSING"), try refused(23, "WXYZ", "QUOTE_MISSING"),
    ])
    #expect(count.symbols.map(\.symbol) == ["WXYZ", "EFGH", "QRST"])
    #expect(count.symbols.map(\.count) == [2, 1, 1])
    #expect(count.symbols.map(\.times) == ["11:21\u{2013}11:24", "11:23", "11:22"])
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
    #expect(ReasonParam.amount("1240.5000") == "$1,240.50")
    // Every decimal sent is shown: nothing is rounded.
    #expect(ReasonParam.amount("1240.505") == "$1,240.505")
    #expect(ReasonParam.amount("0.004") == "$0.004")
    #expect(ReasonParam.amount("-1000.001") == "\u{2212}$1,000.001")
  }

  @Test("What is not wholly a number is no amount, and its sentence is not said",
    arguments: ["soon", "1240 USD", "12abc", "1E+3", "1,240", ".5", ""])
  func notAmounts(value: String) {
    #expect(ReasonParam.amount(value) == nil)
    #expect(RefusalReason.notionalOverCap.text(["notional": value, "cap": "1000"]) == nil)
  }

  @Test("A refusal at the entry's own limits says its values", arguments: [
    ("SPREAD_TOO_WIDE", ["spread": "3.1", "limit": "2"], "Spread 3.1%, limit 2%"),
    ("BEFORE_FIRST_ENTRY", ["time": "09:45"], "No new entries before 09:45"),
    ("STRATEGY_NOT_EXTENDED", ["strategy": "price-action"], "price-action may not enter outside regular hours"),
    ("PRICE_OUTSIDE_WINDOW", ["ask": "9.8", "entry_low": "10"], "Ask 9.8 under the lowest entry price 10"),
    ("PRICE_OUTSIDE_WINDOW", ["ask": "11", "entry_low": "10", "limit": "10.5"], "Ask 11 outside the entry range 10–10.5"),
  ])
  func entryLimits(code: String, params: [String: String], says: String) {
    #expect(ApiText.refusalDetail(code: code, params: params) == says)
  }

  @Test("The day's, the week's and the buying power's amounts read as every other amount")
  func money() {
    let sum = ["realized": "4100", "reserved": "900", "new": "50", "total": "5050", "ceiling": "5000"]
    #expect(RefusalReason.weeklyCeiling.text(sum)
      == "This week $4,100 + reserved $900 + this trade $50 = $5,050, over the weekly limit of $5,000")
    #expect(ApiText.refusalDetail(code: "DAILY_CEILING", params: sum)
      == "Realized $4,100 + reserved $900 + this trade $50 = $5,050, over the daily limit of $5,000")
    #expect(ApiText.refusalDetail(code: "BUYING_POWER_SHORT",
      params: ["value": "990.5", "free": "600", "buying_power": "1600", "committed": "1000"])
      == "Order value $990.50 over the free buying power $600 (buying power $1,600, open trades $1,000)")
  }
}
