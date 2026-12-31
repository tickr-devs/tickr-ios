import Foundation
import Testing
@testable import TickrKit

/// A limit's second figure, a share of the account.
@Suite struct TradingRulesShareTests {
  private static let dayKey = "risk.max_daily_loss_percent"

  private func percent(_ text: String) throws -> Decimal { try DecimalString(text).value }

  /// The bot's account document with the daily loss `day` in force, nil before it read the balance.
  private func account(day: String?, readAt: String = "2026-11-16T15:00:00.000Z") throws -> AccountV1 {
    try Rules.account(readAt: readAt, limits: day.map {
      ["planned_loss_usd": "50", "position_notional_cap_usd": "1000", "max_daily_loss_usd": $0]
    } ?? NSNull())
  }

  @Test(arguments: [
    ("5%", "5"), ("0.5", "0.5"), ("0,5%", "0.5"), (".5", "0.5"), ("7.", "7"), ("12.5 %", "12.5"), ("", nil), ("%", nil),
    (".", nil), ("1.2.3", nil), ("12,5,5", nil), ("1,000.5", nil), ("5..", nil),
  ] as [(String, String?)])
  func aTypedShareKeepsItsDecimals(text: String, share: String?) throws {
    #expect(try TradingRules.typedShare(text) == share.map(percent))
  }

  @Test func onlyTheThreeMoneyLimitsHaveAShare() throws {
    let rules = try Rules.read()
    #expect(TradingRule.allCases.filter(rules.offersShare) == [.dailyLoss, .tradeLoss, .positionSize])
    #expect(rules.value(.dailyLoss) == RuleValue(amount: 5000, share: 0))
  }

  /// A bot older than the shares keeps its dollar limits and offers no share.
  @Test func anOlderBotKeepsTheRuleWithoutAShare() throws {
    let rules = try Rules.read(without: Self.dayKey)
    #expect(rules.offers(.dailyLoss))
    #expect(!rules.offersShare(.dailyLoss))
    #expect(rules.startingShare(.dailyLoss) == nil)
    #expect(rules.drafts(.dailyLoss, RuleValue(amount: 4000)).map(\.key) == ["risk.max_daily_loss_usd"])
  }

  /// A share whose effect the app cannot say goes alone, and no put-back moves it unseen.
  @Test func aShareWithAnUnknownEffectIsNeitherOfferedNorPutBack() throws {
    let change = Rules.version(1, [.init(Self.dayKey, "0", "5", "written")])
    let rules = try Rules.read([Self.dayKey: "5"], versions: [change], words: [Self.dayKey: ["applies": "when_flat"]])
    #expect(rules.offers(.dailyLoss))
    #expect(!rules.offersShare(.dailyLoss))
    #expect(rules.putBack(before: 1) == nil)
    #expect(rules.putBackMovesOthers(before: 1))
  }

  @Test func aShareStartsStepsAndStopsWithinTheBotsBounds() throws {
    let rules = try Rules.read()
    #expect(rules.startingShare(.dailyLoss) == 5)
    #expect(try rules.startingShare(.tradeLoss) == percent("0.5"))
    #expect(rules.startingShare(.positionSize) == 10)
    #expect(try rules.stepped(.dailyLoss, .share, from: 5, up: true) == percent("5.5"))
    #expect(try rules.stepped(.tradeLoss, .share, from: percent("0.5"), up: false) == percent("0.4"))
    #expect(try rules.stepped(.tradeLoss, .share, from: percent("0.1"), up: false) == percent("0.1"))
    #expect(rules.stepped(.positionSize, .share, from: 100, up: true) == 100)
    #expect(try rules.clamped(.dailyLoss, percent("0.37"), .share) == percent("0.3"))
  }

  @Test func turningAShareOnIsStricterAndOffIsLooser() throws {
    #expect(try Rules.read().effect(.dailyLoss, RuleValue(amount: 5000, share: 5)) == .atOnce)
    let rules = try Rules.read([Self.dayKey: "5"])
    #expect(rules.effect(.dailyLoss, RuleValue(amount: 5000, share: 5)) == .same)
    #expect(rules.effect(.dailyLoss, RuleValue(amount: 5000, share: 4)) == .atOnce)
    #expect(rules.effect(.dailyLoss, RuleValue(amount: 5000, share: 6)) == .nextDay(loosens: true))
    #expect(rules.effect(.dailyLoss, RuleValue(amount: 5000, share: 0)) == .nextDay(loosens: true))
    // Stricter dollars with a looser share ask the owner and wait.
    #expect(rules.effect(.dailyLoss, RuleValue(amount: 4000, share: 6)) == .nextDay(loosens: true))
    #expect(try rules.drafts(.dailyLoss, RuleValue(amount: 4000, share: percent("4.5"))).map(\.value) == ["4000", "4.5"])
  }

  /// What waits and what a change moved name only the figure that moved.
  @Test func aMovedShareIsTheOnlyFigureOfItsChange() throws {
    let change = Rules.version(1, [.init(Self.dayKey, "5", "0", "pending")])
    let rules = try Rules.read([Self.dayKey: "5"], versions: [change])
    #expect(rules.waitingValue(.dailyLoss) == RuleValue(amount: nil, share: 0))
    let line = try #require(rules.history.first?.lines.first)
    #expect(line.rule == .dailyLoss)
    #expect(line.before == RuleValue(amount: nil, share: 5))
    #expect(line.after == RuleValue(amount: nil, share: 0))
    let amount = Rules.version(1, [.init("risk.max_daily_loss_usd", "5000", "6000", "pending")])
    #expect(try Rules.read(versions: [amount]).waitingValue(.dailyLoss) == RuleValue(amount: 6000))
  }

  @Test func puttingBackRestoresTheShare() throws {
    let change = Rules.version(1, [.init(Self.dayKey, "0", "5", "written")])
    let line = try #require(try Rules.read([Self.dayKey: "5"], versions: [change]).putBack(before: 1)?.lines.first)
    #expect(line.now == RuleValue(amount: 5000, share: 5))
    #expect(line.then == RuleValue(amount: 5000, share: 0))
    #expect(line.effect == .nextDay(loosens: true))
  }

  /// The dollars that count come from the bot, never from the app's own arithmetic.
  @Test func theDollarsInForceAreTheBots() throws {
    let on = try Rules.read([Self.dayKey: "5"])
    #expect(on.inForce(.dailyLoss, try account(day: "512.34")) == .known(try percent("512.34")))
    #expect(on.inForce(.dailyLoss, try account(day: nil)) == .unread)
    #expect(on.inForce(.dailyLoss, try Rules.account(limits: nil)) == .unknown)
    #expect(on.inForce(.dailyLoss, nil) == .unknown)
    #expect(on.inForce(.weeklyLoss, try account(day: "512.34")) == .amount)
    #expect(try Rules.read().inForce(.dailyLoss, try account(day: "512.34")) == .amount)
  }

  /// The account the bot wrote before a change has the dollars of the rules before it.
  @Test func dollarsFromBeforeTheLastChangeSayNothing() throws {
    let rules = try Rules.read([Self.dayKey: "5"], versions: [Rules.version(1, [.init(Self.dayKey, "0", "5", "written")])])
    let before = try account(day: "5000", readAt: "2026-11-16T11:00:00.000Z")
    #expect(rules.inForce(.dailyLoss, before) == .unknown)
    let after = try account(day: "512.34", readAt: "2026-11-16T11:00:01.000Z")
    #expect(rules.inForce(.dailyLoss, after) == .known(try percent("512.34")))
  }

  /// The app can neither say what a waiting share it does not understand means nor cancel it.
  @Test func aWaitingShareWithAnUnknownEffectIsNotShownAsWaiting() throws {
    let share = Rules.Change(Self.dayKey, "5", "6", "pending")
    let words = [Self.dayKey: ["loosens": "sideways"]]
    let alone = try Rules.read([Self.dayKey: "5"], versions: [Rules.version(1, [share])], words: words)
    #expect(alone.waitingValue(.dailyLoss) == nil)
    #expect(alone.waitingCount == 0)
    let amount = Rules.Change("risk.max_daily_loss_usd", "5000", "6000", "pending")
    let both = try Rules.read([Self.dayKey: "5"], versions: [Rules.version(1, [amount, share])], words: words)
    #expect(both.waitingValue(.dailyLoss) == RuleValue(amount: 6000))
  }
}
