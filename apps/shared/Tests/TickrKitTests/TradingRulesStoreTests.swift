import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// Answers the settings reads and writes, keeping what was asked.
private final class RulesAnswers: APITransport {
  struct State {
    var asked: [URLRequest] = []
    var values: [String: String] = [:]
    var refusal: Data?
    var down = false
    var history: [[String: Any]] = []
    var words: [String: [String: String]] = [:]
    /// The answer of every write is lost.
    var losesWrite = false
    /// The answer of every read after a write is lost.
    var losesReadsAfterWrite = false
  }

  let state = Mutex(State())

  var writes: [URLRequest] { state.withLock { $0.asked.filter { $0.httpMethod == APIClient.post } } }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let now = state.withLock { state in
      state.asked.append(request)
      return state
    }
    let written = !writes.isEmpty
    let isWrite = request.httpMethod == APIClient.post
    if now.losesWrite && isWrite { throw URLError(.timedOut) }
    if now.losesReadsAfterWrite && written && !isWrite { throw URLError(.timedOut) }
    if now.down { throw URLError(.notConnectedToInternet) }
    let url = try #require(request.url)
    var status = 200
    let data: Data
    switch url.path {
    case APIClient.settingsSchemaPath: data = try Rules.schema(words: now.words)
    case APIClient.settingsValuesPath: data = try Rules.values(now.values)
    case APIClient.settingsHistoryPath: data = try Rules.history(now.history)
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
    #expect(store.changeError?.contains("no passcode") == true)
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

  /// A rule whose effect the app cannot say is not sent, whoever asks.
  @Test(arguments: [["applies": "when_flat"], ["applies": "someday"], ["loosens": "sideways"]])
  func aRuleThatIsNotOfferedIsNeverSent(words: [String: String]) async throws {
    let bot = RulesAnswers()
    bot.state.withLock { $0.words = ["risk.max_daily_loss_usd": words] }
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    for amount in [Decimal(4000), 6000] {
      let took = await store.set(.dailyLoss, to: RuleValue(amount: amount), client: try client(bot)) { .confirmed }
      #expect(!took)
    }
    #expect(bot.writes.isEmpty)
    #expect(store.phase == .ready)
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

  /// An answer that never came is settled by reading the bot: one write, never a second.
  @Test func aLostAnswerIsReadBackAndNeverSentAgain() async throws {
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    bot.state.withLock { $0.losesWrite = true }
    let unknown = await store.set(.dailyLoss, to: RuleValue(amount: 4000), client: try client(bot)) { .confirmed }
    #expect(!unknown)
    #expect(bot.writes.count == 1)
    #expect(store.changeError == String(localized: TradingRulesText.answerLost))
    #expect(store.phase == .ready)
    bot.state.withLock { $0.values = ["risk.max_daily_loss_usd": "4500"] }
    let took = await store.set(.dailyLoss, to: RuleValue(amount: 4500), client: try client(bot)) { .confirmed }
    #expect(took)
    #expect(bot.writes.count == 2)
    #expect(store.changeError == nil)
    #expect(store.phase == .done)
  }

  /// Without a network the change never left the device: the bot cannot have made it, and it may be sent again.
  @Test func aChangeWithoutANetworkIsNotSent() async throws {
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    bot.state.withLock { $0.down = true }
    let sent = await store.set(.dailyLoss, to: RuleValue(amount: 4000), client: try client(bot)) { .confirmed }
    #expect(!sent)
    #expect(store.changeError == String(localized: TradingRulesText.notSentOffline))
    #expect(store.phase == .ready)
    bot.state.withLock { $0.down = false }
    #expect(await store.set(.dailyLoss, to: RuleValue(amount: 4000), client: try client(bot)) { .confirmed })
    #expect(store.changeError == nil)
  }

  /// The bot took the change and then went quiet: the old values are not shown as the new ones.
  @Test func aChangeTakenButNotReadIsNotCalledDone() async throws {
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    bot.state.withLock { $0.losesReadsAfterWrite = true }
    let took = await store.set(.dailyLoss, to: RuleValue(amount: 4000), client: try client(bot)) { .confirmed }
    #expect(!took)
    #expect(store.changeError == String(localized: TradingRulesText.savedUnread))
    #expect(store.phase == .ready)
    #expect(store.changed.isEmpty)
  }

  @Test func cancellingAWaitingChangeSendsThePresentValueWithoutAsking() async throws {
    let bot = RulesAnswers()
    bot.state.withLock {
      $0.history = [Rules.version(1, [.init("risk.max_daily_loss_usd", "5000", "6000", "pending")])]
    }
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    #expect(!(await store.cancelWaiting(.tradeLoss, client: try client(bot))))
    #expect(bot.writes.isEmpty)
    bot.state.withLock { $0.history = [] }
    #expect(await store.cancelWaiting(.dailyLoss, client: try client(bot)))
    let sent = try body(bot.writes.first)
    #expect(bot.writes.count == 1)
    #expect(sent["changes"] as? [[String: String]] == [
      ["owner": "platform", "key": "risk.max_daily_loss_usd", "value": "5000"],
      ["owner": "platform", "key": "risk.max_daily_loss_percent", "value": "0"],
    ])
    #expect(sent["biometric_confirmed"] as? Bool == false)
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

  /// The dollars in force stay with the rules when the link goes; a change makes them old.
  @Test func theKeptDollarsGoWithAChangeAndTheAddress() async throws {
    let account = try Rules.account(limits: NSNull())
    let bot = RulesAnswers()
    let store = TradingRulesStore()
    await store.refresh(try client(bot))
    store.keep(account)
    bot.state.withLock { $0.down = true }
    await store.refresh(try client(bot))
    #expect(store.account == account)
    bot.state.withLock { $0.down = false }
    #expect(await store.set(.dailyLoss, to: RuleValue(amount: 4000), client: try client(bot)) { .confirmed })
    #expect(store.account == nil)
    store.keep(account)
    store.clear()
    #expect(store.account == nil)
  }

  @Test func puttingBackSendsTheVersion() async throws {
    let rules = try Rules.read(["risk.planned_loss_usd": "50"], versions: [
      Rules.version(1, [.init("risk.planned_loss_usd", "40", "50", "written")]),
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
