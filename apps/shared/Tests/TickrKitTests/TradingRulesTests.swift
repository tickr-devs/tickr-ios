import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// The settings documents of a bot with every rule, as the bot writes them.
private enum Rules {
  static let day = "2026-11-17T09:00:00.000Z"

  static let numbers: [(key: String, value: String, loosens: String, minimum: String, inclusive: Bool)] = [
    ("risk.planned_loss_usd", "50", "raise", "0", false),
    ("risk.position_notional_cap_usd", "1000", "raise", "0", false),
    ("risk.max_daily_loss_usd", "5000", "raise", "0", false),
    ("risk.max_weekly_loss_usd", "0", "raise_or_off", "0", true),
    ("risk.max_open_positions", "20", "raise", "1", true),
    ("risk.stop_out_streak_limit", "0", "raise_or_off", "0", true),
    ("risk.symbol_cooldown_minutes_after_loss", "30", "lower", "1", true),
    ("risk.min_daily_room_usd", "25", "lower", "0", true),
  ]

  static let switches: [(key: String, loosens: String, applies: String)] = [
    ("risk.symbol_cooldown_after_loss_enabled", "lower", "at_once"),
    ("session.premarket_enabled", "raise", "next_session"),
    ("session.postmarket_enabled", "raise", "next_session"),
  ]

  static func spec(_ key: String, kind: String, applies: String, loosens: String, minimum: String?, inclusive: Bool)
    -> [String: Any] {
    ["owner": "platform", "key": key, "kind": kind, "unit": "usd", "group": "risk", "description_en": "Words",
      "description_es": "Palabras", "applies": applies, "loosens": loosens, "needs_face_id": true,
      "requires_retraining": false, "minimum": minimum ?? NSNull(), "minimum_inclusive": inclusive,
      "maximum": key == "risk.max_open_positions" ? "20" : NSNull(), "step": minimum == nil ? NSNull() : "1"]
  }

  static func schema() throws -> Data {
    let settings = numbers.map {
      spec($0.key, kind: "decimal", applies: "at_once", loosens: $0.loosens, minimum: $0.minimum, inclusive: $0.inclusive)
    } + switches.map { spec($0.key, kind: "bool", applies: $0.applies, loosens: $0.loosens, minimum: nil, inclusive: true) }
    return try JSONSerialization.data(withJSONObject: ["api_version": 1, "settings": settings, "rules": [
      ["owner": "platform", "name": "room", "left": "risk.min_daily_room_usd", "compare": "<",
        "right": "risk.max_daily_loss_usd", "description_en": "Words", "description_es": "Palabras"],
    ]] as [String: Any])
  }

  static func values(_ changed: [String: String] = [:], without: String? = nil) throws -> Data {
    var all = Dictionary(uniqueKeysWithValues: numbers.map { ($0.key, $0.value) })
    for item in switches { all[item.key] = "true" }
    all.merge(changed) { $1 }
    let items: [[String: Any]] = all.map {
      ["owner": "platform", "key": $0.key, "value": $0.key == without ? NSNull() : $0.value]
    }
    return try JSONSerialization.data(withJSONObject: ["api_version": 1, "next_day_opens_at": day, "values": items,
      "files": [["owner": "platform", "file": "config/bot.toml", "digest": "d1"],
        ["owner": "price-action-v3", "file": "strategy.toml", "digest": "d2"]]] as [String: Any])
  }

  typealias Change = (key: String, before: String, after: String, state: String)

  static func version(_ number: Int, _ changes: [Change], kind: String = "apply", state: String = "done",
    device: String? = "iPhone") -> [String: Any] {
    ["version": number, "kind": kind, "at": "2026-11-16T1\(number):00:00.000Z", "device": "phone",
      "device_name": device ?? NSNull(), "biometric_confirmed": false, "rollback_to": NSNull(), "state": state,
      "files": [Any](), "changes": changes.map {
        ["owner": "platform", "key": $0.key, "before": $0.before, "after": $0.after, "applies": "at_once",
          "state": $0.state, "effective_after": NSNull(), "settled_by": NSNull()] as [String: Any]
      }]
  }

  static func history(_ versions: [[String: Any]] = []) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["api_version": 1, "versions": versions] as [String: Any])
  }

  static func read(_ changed: [String: String] = [:], without: String? = nil, versions: [[String: Any]] = []) throws
    -> TradingRules {
    let decoder = Wire.decoder()
    return try TradingRules(schema: decoder.decode(SettingsSchemaV1.self, from: schema()),
      values: decoder.decode(SettingsValuesV1.self, from: values(changed, without: without)),
      history: decoder.decode(SettingsHistoryV1.self, from: history(versions)))
  }
}

/// What the "Trading rules" screens show and offer, from the bot's settings.
@Suite struct TradingRulesTests {
  @Test(arguments: [("$5,000", 5000), ("30", 30), ("30\u{00A0}min", 30), ("50.75", 50), ("", nil), ("min", nil), (".5", nil)] as [(String, Int?)])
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
    #expect(rules.value(.dailyLoss) == RuleValue(amount: 5000))
    #expect(rules.value(.weeklyLoss) == RuleValue(amount: 0, isOn: false))
    #expect(rules.value(.lossPause) == RuleValue(amount: 30))
    #expect(rules.value(.premarket) == RuleValue(amount: nil))
    #expect(rules.nextDay == (try WireTime(Rules.day)).date)
    #expect(rules.waitingCount == 0)
  }

  @Test func aRuleTheBotDoesNotHoldIsNotOffered() throws {
    let rules = try Rules.read(without: "risk.planned_loss_usd")
    #expect(!rules.offers(.tradeLoss))
    #expect(rules.offers(.positionSize))
  }

  @Test(arguments: [
    (TradingRule.dailyLoss, RuleValue(amount: 4000), RuleEffect.atOnce),
    (.dailyLoss, RuleValue(amount: 6000), .nextDay(loosens: true)),
    (.dailyLoss, RuleValue(amount: 5000), .same),
    // Off is the loosest: any limit is stricter.
    (.weeklyLoss, RuleValue(amount: 10000), .atOnce),
    // A shorter pause and no pause loosen, a longer one does not.
    (.lossPause, RuleValue(amount: 15), .nextDay(loosens: true)),
    (.lossPause, RuleValue(amount: 30, isOn: false), .nextDay(loosens: true)),
    (.lossPause, RuleValue(amount: 45), .atOnce),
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
    #expect(rules.startingAmount(.weeklyLoss) == 10000)
    #expect(rules.startingAmount(.lossStreak) == 5)
    // Turned on again the pause is never shorter than it was: that part would wait a day.
    let paused = try Rules.read(["risk.symbol_cooldown_after_loss_enabled": "false"])
    #expect(paused.least(.lossPause) == 30)
    #expect(paused.effect(.lossPause, RuleValue(amount: 30)) == .atOnce)
  }

  @Test func theOpenRiskIsTheLossOfEveryTradeTogether() throws {
    let rules = try Rules.read()
    #expect(rules.openRisk(.tradeLoss, at: 60) == 1200)
    #expect(rules.openRisk(.openPositions, at: 10) == 500)
    #expect(rules.openRisk(.dailyLoss, at: 10) == nil)
  }

  @Test func aWaitingChangeIsShownUntilItIsSettled() throws {
    let waiting = Rules.version(1, [("risk.max_daily_loss_usd", "5000", "6000", "pending")])
    let rules = try Rules.read(versions: [waiting])
    #expect(rules.value(.dailyLoss)?.amount == 5000)
    #expect(rules.waitingValue(.dailyLoss)?.amount == 6000)
    #expect(rules.waitingCount == 1)
    #expect(rules.history.first?.waits == true)
    let settled = Rules.version(1, [("risk.max_daily_loss_usd", "5000", "6000", "superseded")])
    #expect(try Rules.read(versions: [settled]).waitingValue(.dailyLoss) == nil)
  }

  @Test func theHistoryListsTheOwnersChangesNewestFirst() throws {
    let rules = try Rules.read(versions: [
      Rules.version(1, [("risk.planned_loss_usd", "60", "50", "written")]),
      Rules.version(2, [("risk.max_daily_loss_usd", "4000", "5000", "promoted")]),
      Rules.version(3, [("risk.max_daily_loss_usd", "4000", "5000", "written")], kind: "promote", device: nil),
      Rules.version(4, [("risk.symbol_cooldown_after_loss_enabled", "true", "false", "pending"),
        ("risk.symbol_cooldown_minutes_after_loss", "30", "45", "written")]),
      Rules.version(5, [("risk.max_quote_age_seconds", "5", "3", "written")], kind: "rollback"),
      Rules.version(6, [("risk.planned_loss_usd", "50", "40", "written")], state: "not_written"),
    ])
    let history = rules.history
    #expect(history.map(\.id) == [6, 5, 4, 2, 1])
    #expect(history.map(\.notSaved) == [true, false, false, false, false])
    #expect(history.map(\.putBack) == [false, true, false, false, false])
    #expect(history[4].device == "iPhone")
    #expect(history[4].lines == [RuleChangeLine(rule: .tradeLoss, other: nil, before: RuleValue(amount: 60),
      after: RuleValue(amount: 50))])
    // Both settings of the pause are one line.
    #expect(history[2].lines == [RuleChangeLine(rule: .lossPause, other: nil, before: RuleValue(amount: 30),
      after: RuleValue(amount: 45, isOn: false))])
    #expect(history[1].lines.first?.rule == nil)
  }

  @Test func puttingBackUndoesTheChangeAndEveryLaterOne() throws {
    // 60 → 50 (1), size 1500 → 1000 (2), 50 → 40 (3).
    let rules = try Rules.read(["risk.planned_loss_usd": "40"], versions: [
      Rules.version(1, [("risk.planned_loss_usd", "60", "50", "written")]),
      Rules.version(2, [("risk.position_notional_cap_usd", "1500", "1000", "written")]),
      Rules.version(3, [("risk.planned_loss_usd", "50", "40", "written")]),
    ])
    let plan = try #require(rules.putBack(before: 2))
    #expect(plan.version == 1)
    #expect(plan.lines == [
      PutBackPlan.Line(rule: .tradeLoss, now: RuleValue(amount: 40), then: RuleValue(amount: 50),
        effect: .nextDay(loosens: true)),
      PutBackPlan.Line(rule: .positionSize, now: RuleValue(amount: 1000), then: RuleValue(amount: 1500),
        effect: .nextDay(loosens: true)),
    ])
    #expect(plan.effect.needsOwner)
    #expect(rules.putBack(before: 1)?.version == 0)
    #expect(rules.putBack(before: 9) == nil)
  }

  @Test func puttingBackSkipsAVersionThatNeverAppliedAndCancelsAWaitingChange() throws {
    let rules = try Rules.read(versions: [
      Rules.version(1, [("risk.planned_loss_usd", "50", "45", "written")], state: "not_written"),
      Rules.version(2, [("risk.max_daily_loss_usd", "5000", "6000", "pending")]),
    ])
    let plan = try #require(rules.putBack(before: 2))
    #expect(plan.version == 0)
    #expect(plan.lines == [PutBackPlan.Line(rule: .dailyLoss, now: RuleValue(amount: 5000),
      then: RuleValue(amount: 5000), effect: .same)])
    #expect(!plan.effect.needsOwner)
  }
}

/// Answers the settings reads and writes, keeping what was asked.
private final class RulesAnswers: APITransport {
  struct State {
    var asked: [URLRequest] = []
    var values: [String: String] = [:]
    var refusal: Data?
    var down = false
  }

  let state = Mutex(State())

  var writes: [URLRequest] { state.withLock { $0.asked.filter { $0.httpMethod == APIClient.post } } }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let now = state.withLock { state in
      state.asked.append(request)
      return state
    }
    if now.down { throw URLError(.notConnectedToInternet) }
    let url = try #require(request.url)
    var status = 200
    let data: Data
    switch url.path {
    case APIClient.settingsSchemaPath: data = try Rules.schema()
    case APIClient.settingsValuesPath: data = try Rules.values(now.values)
    case APIClient.settingsHistoryPath: data = try Rules.history()
    default:
      if let refusal = now.refusal {
        status = 409
        data = refusal
      } else {
        data = try fixture("settings-applied-v1.json")
      }
    }
    let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil))
    return (data, response)
  }
}

/// A change of a rule: sent once with the owner's check, then the rules are read again.
@MainActor
@Suite struct TradingRulesStoreTests {
  private func client(_ transport: RulesAnswers) throws -> APIClient {
    APIClient(baseURL: try #require(URL(string: "http://127.0.0.1:8766")), transport: transport)
  }

  private func body(_ request: URLRequest?) throws -> [String: Any] {
    let data = try #require(request?.httpBody)
    return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
  }

  @Test func aStricterRuleIsSentOnceWithoutAsking() async throws {
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    bot.state.withLock { $0.values = ["risk.max_daily_loss_usd": "4000"] }
    var asked = 0
    let took = await store.set(.dailyLoss, to: RuleValue(amount: 4000), client: try client(bot)) {
      asked += 1
      return .confirmed
    }
    #expect(took)
    #expect(asked == 0)
    #expect(bot.writes.count == 1)
    let sent = try body(bot.writes.first)
    #expect(sent["changes"] as? [[String: String]] == [
      ["owner": "platform", "key": "risk.max_daily_loss_usd", "value": "4000"],
    ])
    // Only the file the change is in.
    #expect(sent["base"] as? [[String: String]] == [["owner": "platform", "digest": "d1"]])
    #expect(sent["biometric_confirmed"] as? Bool == false)
    #expect(store.phase == .done)
    #expect(store.changed == [.dailyLoss])
    #expect(store.rules?.value(.dailyLoss)?.amount == 4000)
    store.settle()
    #expect(store.phase == .ready)
  }

  @Test func aLooserRuleAsksTheOwnerAndANoSendsNothing() async throws {
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    let declined = await store.set(.dailyLoss, to: RuleValue(amount: 6000), client: try client(bot)) { .declined }
    #expect(!declined)
    #expect(bot.writes.isEmpty)
    #expect(store.phase == .ready)
    let took = await store.set(.dailyLoss, to: RuleValue(amount: 6000), client: try client(bot)) { .confirmed }
    #expect(took)
    #expect(try body(bot.writes.first)["biometric_confirmed"] as? Bool == true)
  }

  @Test func aDeviceThatCannotAskSaysWhyAndSendsNothing() async throws {
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    let took = await store.set(.dailyLoss, to: RuleValue(amount: 6000), client: try client(bot)) { .unavailable("no passcode") }
    #expect(!took)
    #expect(bot.writes.isEmpty)
    #expect(store.changeError == "no passcode")
    #expect(store.phase == .ready)
  }

  @Test func theValueTheBotHoldsIsNoChange() async throws {
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    let took = await store.set(.dailyLoss, to: RuleValue(amount: 5000), client: try client(bot)) { .confirmed }
    #expect(!took)
    #expect(bot.writes.isEmpty)
  }

  @Test func aRefusalIsShownAndTheRulesReadAgain() async throws {
    var refusal = try #require(try JSONSerialization.jsonObject(with: fixture("error-v1.json")) as? [String: Any])
    refusal["error"] = "conflict"
    refusal["cause"] = "changed since it was read"
    refusal["cause_codes"] = [Any]()
    let data = try JSONSerialization.data(withJSONObject: refusal)
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    bot.state.withLock {
      $0.refusal = data
      $0.values = ["risk.max_daily_loss_usd": "3000"]
    }
    let took = await store.set(.dailyLoss, to: RuleValue(amount: 4000), client: try client(bot)) { .confirmed }
    #expect(!took)
    #expect(store.changeError != nil)
    #expect(store.phase == .ready)
    #expect(store.rules?.value(.dailyLoss)?.amount == 3000)
  }

  @Test func aLostLinkKeepsTheRulesAndTheirTime() async throws {
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    let readAt = store.readAt
    bot.state.withLock { $0.down = true }
    await store.refresh(try client(bot))
    #expect(store.rules != nil)
    #expect(store.readAt == readAt)
    #expect(store.readError != nil)
    store.clear()
    #expect(store.rules == nil)
  }

  @Test func puttingBackSendsTheVersion() async throws {
    let rules = try Rules.read(["risk.planned_loss_usd": "50"], versions: [
      Rules.version(1, [("risk.planned_loss_usd", "40", "50", "written")]),
    ])
    let plan = try #require(rules.putBack(before: 1))
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    let took = await store.putBack(plan, client: try client(bot)) { .confirmed }
    #expect(took)
    #expect(bot.writes.first?.url?.path == APIClient.settingsRollbackPath)
    #expect(try body(bot.writes.first)["version"] as? Int == 0)
  }
}
