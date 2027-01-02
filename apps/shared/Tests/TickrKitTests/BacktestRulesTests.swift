import Foundation
import Testing
@testable import TickrKit

/// The rules of the fixture's built-in set that stands for the bot, and every limit.
@Suite("Backtest rules")
struct BacktestRulesTests {
  private let limits: [BacktestLimitV1]
  private let rules: BacktestRules

  init() throws {
    let read = try Wire.decoder().decode(BacktestV1.self, from: fixture("backtest-v1.json"))
    limits = read.limits
    rules = BacktestRules(try #require(read.sets.first?.rules))
  }

  private func limit(_ rule: BacktestRule) throws -> BacktestLimitV1 {
    try #require(limits.first { $0.rule == rule.rawValue })
  }

  private func stepped(_ rule: BacktestRule, _ steps: Int, from text: String? = nil) throws -> String? {
    let limit = try limit(rule)
    let start = try text.map { try #require(rules.typed(limit, $0, limits: limits)) } ?? rules
    return start.stepped(limit, by: steps, limits: limits).value(limit)
  }

  @Test func aStepMovesAlongTheRulesOwnGridAndStopsAtItsEnds() throws {
    #expect(try stepped(.risePercent, 1) == "15")
    #expect(try stepped(.risePercent, -1) == "5")
    #expect(try stepped(.risePercent, -5) == "5")
    #expect(try stepped(.risePercent, 1, from: "12") == "15")
    #expect(try stepped(.risePercent, -1, from: "12") == "10")
    #expect(try stepped(.volumeTimes, 1) == "2.5")
    let rise = try limit(.risePercent)
    let least = rules.stepped(rise, by: -1, limits: limits)
    #expect(!least.canStep(rise, by: -1) && least.canStep(rise, by: 1))
  }

  @Test func largeAmountsTakeLargerSteps() throws {
    #expect(try stepped(.positionUsd, 1) == "1050")
    #expect(try stepped(.positionUsd, 1, from: "2000") == "2250")
    #expect(try stepped(.positionUsd, -1, from: "2000") == "1950")
    #expect(try stepped(.positionUsd, 1, from: "10000") == "11000")
  }

  @Test func whatIsTypedStaysWithinTheLimits() throws {
    let rise = try limit(.risePercent)
    #expect(rules.typed(rise, "900", limits: limits)?.value(rise) == "200")
    #expect(rules.typed(rise, "12.5", limits: limits)?.value(rise) == "12.5")
    #expect(rules.typed(rise, "ten", limits: limits) == nil)
    let positions = try limit(.positions)
    #expect(rules.typed(positions, "7.6", limits: limits)?.value(positions) == "8")
  }

  @Test func anOptionalRuleTurnsOnAtItsStartAndOffAgain() throws {
    let trend = try limit(.trendUp), target = try limit(.targetPercent), rise = try limit(.risePercent)
    let on = rules.switched(trend, on: true, limits: limits).switched(target, on: true, limits: limits)
    #expect(on.value(trend) == "true" && on.value(target) == "10")
    #expect(on.switched(trend, on: false, limits: limits).switched(target, on: false, limits: limits) == rules)
    #expect(rules.switched(rise, on: false, limits: limits) == rules)
  }

  @Test func theTimesKeepTheirOrder() throws {
    let from = try limit(.fromTime), to = try limit(.toTime), flat = try limit(.flatTime)
    let late = try #require(rules.typed(from, "19:45", limits: limits))
    #expect(late.value(to) == "19:45" && late.value(flat) == "19:50")
    let early = try #require(rules.typed(flat, "10:00", limits: limits))
    #expect(early.value(to) == "09:55" && early.value(from) == "04:00")
    let first = try #require(early.typed(to, "4:00", limits: limits))
    #expect(first.value(from) == "04:00" && first.value(to) == "04:00" && first.value(flat) == "10:00")
    #expect(rules.typed(from, "25:00", limits: limits) == nil)
  }

  @Test func changesNameTheRuleAndBothValues() throws {
    let rise = try limit(.risePercent), trend = try limit(.trendUp)
    let changed = rules.stepped(rise, by: 1, limits: limits).switched(trend, on: true, limits: limits)
    #expect(changed.changes(from: rules, limits: limits)
      == [BacktestChange(limit: rise, old: "10", new: "15"), BacktestChange(limit: trend, old: nil, new: "true")])
    let written = BacktestRules(rules.rules.map {
      BacktestRuleV1(group: $0.group, rule: $0.rule, value: $0.value == "10" ? "10.0" : $0.value)
    })
    #expect(written.changes(from: rules, limits: limits).isEmpty && written.matches(rules))
    #expect(!changed.matches(rules))
  }

  @Test func everyRuleTheBotSendsHasItsWords() {
    for limit in limits {
      #expect(BacktestText.title(limit) != nil, "\(limit.rule)")
    }
    #expect(Set(limits.map(\.rule)) == Set(BacktestRule.allCases.map(\.rawValue)))
  }
}
