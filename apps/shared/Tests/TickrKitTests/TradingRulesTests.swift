import Foundation
import Testing
@testable import TickrKit

/// What the "Trading rules" screens show and offer, from the bot's settings.
@Suite struct TradingRulesTests {
  @Test(arguments: [
    ("$5,000", 5000), ("30", 30), ("30\u{00A0}min", 30), ("50.75", 50), ("", nil), ("min", nil), (".5", nil),
    // The other region's marks, and a slip that is neither thousands nor cents.
    ("5.000", 5000), ("50,75", 50), ("1.234,50", 1234), ("1,234,567", 1_234_567), ("5,0000", nil), ("5000,000", nil),
    ("0.500", nil), ("0,250", nil), ("0.50", 0),
  ] as [(String, Int?)])
  func aTypedFigureIsItsWholeDigits(text: String, amount: Int?) {
    #expect(TradingRules.typed(text) == amount.map { Decimal($0) })
  }

  @Test func aNearMomentNamesItsNewYorkWeekday() {
    // 09:00 UTC on Tuesday 17 November 2026: 04:00 in New York.
    let date = Date(timeIntervalSince1970: 1_794_906_000)
    let text = ClockText.weekdayMinutes(date, locale: Locale(identifier: "en_US"))
    #expect(text.hasPrefix("Tue"))
    #expect(text.hasSuffix("04:00"))
  }

  @Test func everyRuleReadsItsPresentValue() throws {
    let rules = try Rules.read()
    #expect(TradingRule.allCases.allSatisfy(rules.offers))
    #expect(rules.value(.dailyLoss) == RuleValue(amount: 5000, share: 0))
    #expect(rules.value(.weeklyLoss) == RuleValue(amount: 0, isOn: false))
    #expect(rules.value(.premarket) == RuleValue(amount: nil))
    #expect(rules.nextDay == (try WireTime(Rules.day)).date)
    #expect(rules.waitingCount == 0)
  }

  @Test func aRuleTheBotDoesNotHoldIsNotOffered() throws {
    let rules = try Rules.read(without: "risk.planned_loss_usd")
    #expect(!rules.offers(.tradeLoss))
    #expect(rules.offers(.positionSize))
  }

  /// A setting that waits for a flat bot, or a word of a newer bot, is never shown as milder than it is.
  @Test(arguments: [["applies": "when_flat"], ["applies": "someday"], ["loosens": "sideways"]])
  func aRuleWithAnEffectTheAppCannotSayIsNotOffered(words: [String: String]) throws {
    let rules = try Rules.read(words: ["risk.max_daily_loss_usd": words])
    #expect(!rules.offers(.dailyLoss))
    #expect(rules.offers(.tradeLoss))
  }

  /// The upper bound also stays below a setting the amount must not pass.
  @Test func theEditorStopsBelowASettingItMustNotPass() throws {
    let below = try Rules.read(limits: [Rules.limit("risk.planned_loss_usd", "<", "risk.position_notional_cap_usd")])
    #expect(below.most(.tradeLoss) == 999)
    #expect(below.clamped(.tradeLoss, 2000) == 999)
    let upTo = try Rules.read(limits: [Rules.limit("risk.max_open_positions", "<=", "risk.min_daily_room_usd")])
    #expect(upTo.most(.openPositions) == 20)
    let tighter = try Rules.read(["risk.min_daily_room_usd": "7"],
      limits: [Rules.limit("risk.max_open_positions", "<=", "risk.min_daily_room_usd")])
    #expect(tighter.most(.openPositions) == 7)
  }

  @Test func aStrategySettingKeepsItsOwnWordsInTheHistory() throws {
    let rules = try Rules.read(versions: [Rules.version(1, [
      .init(Rules.strategyKey, "1", "2", "written", owner: Rules.strategy),
      .init("risk.planned_loss_usd", "7", "8", "written", owner: Rules.strategy),
      .init("risk.planned_loss_usd", "60", "50", "written"),
    ])])
    let lines = try #require(rules.history.first?.lines)
    #expect(lines.map(\.other) == ["Trail words", "risk.planned_loss_usd", nil])
    #expect(lines.last?.before == RuleValue(amount: 60))
  }

  /// The bot would also move a setting the screen does not show: the put-back is not offered.
  @Test(arguments: [
    Rules.Change(Rules.strategyKey, "1", "2", "written", owner: Rules.strategy),
    Rules.Change("risk.min_daily_room_usd", "20", "25", "written"),
    Rules.Change("risk.min_daily_room_usd", "25", "20", "pending"),
  ])
  func puttingBackNeverMovesAHiddenSetting(other: Rules.Change) throws {
    let rules = try Rules.read(versions: [
      Rules.version(1, [other]), Rules.version(2, [.init("risk.planned_loss_usd", "60", "50", "written")]),
    ])
    #expect(rules.putBack(before: 1) == nil)
    #expect(rules.putBackMovesOthers(before: 1))
    #expect(rules.putBack(before: 2)?.lines.map(\.rule) == [.tradeLoss])
    #expect(!rules.putBackMovesOthers(before: 2))
  }

  @Test(arguments: [
    (TradingRule.dailyLoss, RuleValue(amount: 4000), RuleEffect.atOnce),
    (.dailyLoss, RuleValue(amount: 6000), .nextDay(loosens: true)),
    (.dailyLoss, RuleValue(amount: 5000), .same),
    // Off is the loosest: any limit is stricter.
    (.weeklyLoss, RuleValue(amount: 10000), .atOnce),
    // Hours wait for the next day both ways; turning one on allows more.
    (.premarket, RuleValue(amount: nil, isOn: false), .nextDay(loosens: false)),
  ])
  func aNewValueMeansWhatTheBotWillDo(rule: TradingRule, value: RuleValue, effect: RuleEffect) throws {
    #expect(try Rules.read().effect(rule, value) == effect)
  }

  @Test func turningALimitOffAndASessionOnLoosens() throws {
    let rules = try Rules.read(["risk.max_weekly_loss_usd": "10000", "session.premarket_enabled": "false"])
    #expect(rules.effect(.weeklyLoss, RuleValue(amount: 10000, isOn: false)) == .nextDay(loosens: true))
    #expect(rules.effect(.premarket, RuleValue(amount: nil)) == .nextDay(loosens: true))
  }

  @Test func theStepIsARoundTenthAndKeepsToRoundFigures() throws {
    let rules = try Rules.read()
    #expect(rules.step(.dailyLoss) == 500)
    #expect(rules.step(.positionSize) == 100)
    #expect(rules.step(.tradeLoss) == 5)
    #expect(rules.step(.openPositions) == 1)
    #expect(rules.stepped(.dailyLoss, from: 5000, up: false) == 4500)
    #expect(rules.stepped(.dailyLoss, from: 4321, up: true) == 4500)
    #expect(rules.stepped(.dailyLoss, from: 4321, up: false) == 4000)
  }

  @Test func theEditorStopsAtTheBotsBounds() throws {
    let rules = try Rules.read()
    // The daily limit stays above the least room a trade needs (25).
    #expect(rules.least(.dailyLoss) == 26)
    #expect(rules.stepped(.dailyLoss, from: 500, up: false) == 26)
    #expect(rules.stepped(.openPositions, from: 20, up: true) == 20)
    #expect(rules.stepped(.openPositions, from: 1, up: false) == 1)
    #expect(rules.least(.weeklyLoss) == 1)
    #expect(rules.least(.tradeLoss) == 1)
    #expect(rules.clamped(.tradeLoss, Decimal(string: "12.75")!) == 12)
  }

  @Test func aLimitTurnedOnStartsFromAUsefulFigure() throws {
    let rules = try Rules.read()
    #expect(rules.startingAmount(.weeklyLoss) == 1000)
    #expect(rules.startingAmount(.lossStreak) == 4)
  }

  @Test func theOpenRiskIsTheLossOfEveryTradeTogether() throws {
    let rules = try Rules.read()
    #expect(rules.openRisk(.tradeLoss, at: 60) == 1200)
    #expect(rules.openRisk(.openPositions, at: 10) == 500)
    #expect(rules.openRisk(.dailyLoss, at: 10) == nil)
  }

  @Test func aWaitingChangeIsShownUntilItIsSettled() throws {
    let waiting = Rules.version(1, [.init("risk.max_daily_loss_usd", "5000", "6000", "pending")])
    let rules = try Rules.read(versions: [waiting])
    #expect(rules.value(.dailyLoss)?.amount == 5000)
    #expect(rules.waitingValue(.dailyLoss)?.amount == 6000)
    #expect(rules.waitingCount == 1)
    #expect(rules.history.first?.waits == true)
    let settled = Rules.version(1, [.init("risk.max_daily_loss_usd", "5000", "6000", "superseded")])
    let after = try Rules.read(versions: [settled])
    #expect(after.waitingValue(.dailyLoss) == nil)
    #expect(after.history.first?.dropped == true && after.history.first?.waits == false)
  }

  @Test func theHistoryListsTheOwnersChangesNewestFirst() throws {
    let rules = try Rules.read(versions: [
      Rules.version(1, [.init("risk.planned_loss_usd", "60", "50", "written")]),
      Rules.version(2, [.init("risk.max_daily_loss_usd", "4000", "5000", "promoted")]),
      Rules.version(3, [.init("risk.max_daily_loss_usd", "4000", "5000", "written")], kind: "promote", device: nil),
      Rules.version(4, [.init("risk.symbol_cooldown_after_loss_enabled", "true", "false", "pending"),
        .init("risk.symbol_cooldown_minutes_after_loss", "30", "45", "written")]),
      Rules.version(5, [.init("risk.max_quote_age_seconds", "5", "3", "written")], kind: "rollback"),
      Rules.version(6, [.init("risk.planned_loss_usd", "50", "40", "written")], state: "not_written"),
    ])
    let history = rules.history
    #expect(history.allSatisfy { !$0.dropped })
    #expect(history.map(\.id) == [6, 5, 4, 2, 1])
    #expect(history.map(\.notSaved) == [true, false, false, false, false])
    #expect(history.map(\.putBack) == [false, true, false, false, false])
    #expect(history[4].device == "iPhone")
    #expect(history[4].lines == [RuleChangeLine(rule: .tradeLoss, other: nil, before: RuleValue(amount: 60),
      after: RuleValue(amount: 50))])
    // Settings the bot no longer has keep their own line and name.
    #expect(history[2].lines.map(\.rule) == [nil, nil])
    #expect(history[2].lines.first?.other == "risk.symbol_cooldown_after_loss_enabled")
    #expect(history[1].lines.first?.rule == nil)
  }

  @Test func puttingBackUndoesTheChangeAndEveryLaterOne() throws {
    // 60 → 50 (1), size 1500 → 1000 (2), 50 → 40 (3).
    let rules = try Rules.read(["risk.planned_loss_usd": "40"], versions: [
      Rules.version(1, [.init("risk.planned_loss_usd", "60", "50", "written")]),
      Rules.version(2, [.init("risk.position_notional_cap_usd", "1500", "1000", "written")]),
      Rules.version(3, [.init("risk.planned_loss_usd", "50", "40", "written")]),
    ])
    let plan = try #require(rules.putBack(before: 2))
    #expect(plan.version == 1)
    #expect(plan.lines == [
      PutBackPlan.Line(rule: .tradeLoss, now: RuleValue(amount: 40, share: 0),
        then: RuleValue(amount: 50, share: 0),
        effect: .nextDay(loosens: true)),
      PutBackPlan.Line(rule: .positionSize, now: RuleValue(amount: 1000, share: 0),
        then: RuleValue(amount: 1500, share: 0),
        effect: .nextDay(loosens: true)),
    ])
    #expect(plan.effect.needsOwner)
    #expect(rules.putBack(before: 1)?.version == 0)
    #expect(rules.putBack(before: 9) == nil)
  }

  @Test func puttingBackSkipsAVersionThatNeverAppliedAndCancelsAWaitingChange() throws {
    let rules = try Rules.read(versions: [
      Rules.version(1, [.init("risk.planned_loss_usd", "50", "45", "written")], state: "not_written"),
      Rules.version(2, [.init("risk.max_daily_loss_usd", "5000", "6000", "pending")]),
    ])
    let plan = try #require(rules.putBack(before: 2))
    #expect(plan.version == 0)
    #expect(plan.lines == [PutBackPlan.Line(rule: .dailyLoss, now: RuleValue(amount: 5000, share: 0),
      then: RuleValue(amount: 5000, share: 0), effect: .same)])
    #expect(!plan.effect.needsOwner)
  }
}
