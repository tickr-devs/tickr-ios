import Foundation
import Testing
@testable import TickrKit

@Suite struct BrokerKeyCardTests {
  static let paper = "sandbox"
  static let live = "production"

  static func card(_ file: String, running: String? = paper) throws -> BrokerKeyCard {
    BrokerKeyCard(try Wire.decoder().decode(BrokerV1.self, from: fixture(file)), running: running)
  }

  /// The document with its first environment's key changed.
  static func card(
    key: [String: Any], change: [String: Any]? = nil, running: String? = paper, realMoney: Bool = false
  ) throws -> BrokerKeyCard {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("broker-v1.replace-pending.json"))
      as? [String: Any])
    var environments = try #require(object["environments"] as? [[String: Any]])
    var active = try #require(environments[0]["active"] as? [String: Any])
    active.merge(key) { $1 }
    environments[0]["active"] = active
    environments[0]["real_money"] = realMoney
    if let change {
      var pending = try #require(environments[0]["change"] as? [String: Any])
      pending.merge(change) { $1 }
      environments[0]["change"] = pending
    } else {
      environments[0]["change"] = NSNull()
    }
    object["environments"] = environments
    return BrokerKeyCard(try Wire.decoder().decode(BrokerV1.self, from: JSONSerialization.data(withJSONObject: object)),
      running: running)
  }

  @Test func aPaperKeyWorksAndALiveKeyWaitsForLiveTrading() throws {
    let card = try Self.card("broker-v1.json")
    #expect(card.rows.map(\.state) == [.working, .checked])
    #expect(card.rows.map(\.masked) == ["···8K2Q", "···M3V9"])
    #expect(card.rows.map(\.alarms) == [false, false])
  }

  @Test func theLiveKeyWorksOnceLiveTradingIsOn() throws {
    #expect(try Self.card("broker-v1.live-on.json", running: Self.live).rows.last?.state == .working)
  }

  @Test func onlyTheModeTheBotTradesInAlarmsWithoutAKey() throws {
    let card = try Self.card("broker-v1.disconnected.json")
    #expect(card.rows.map(\.state) == [.missing, .missing])
    #expect(card.rows.map(\.alarms) == [true, false])
    #expect(card.rows.map(\.masked) == [nil, nil])
  }

  @Test func aReplacementIsASecondRow() throws {
    let rows = try Self.card("broker-v1.replace-pending.json").rows
    #expect(rows.map(\.state) == [.working, .atRestart(replaces: true)])
    #expect(rows.map(\.masked) == ["···8K2Q", "···7Z1A"])
    #expect(Set(rows.map(\.id)).count == rows.count)
  }

  @Test func aRemovalIsSaidOnTheKeyItself() throws {
    #expect(try Self.card("broker-v1.remove-when-flat.json").rows.map(\.state) == [.removing])
  }

  @Test func aRemovalAtOnceDoesNotWaitForTheTrades() throws {
    let rows = try Self.card(key: [:], change: ["kind": "remove_now", "state": "applying"]).rows
    #expect(rows.map(\.state) == [.removingNow])
    #expect(rows.first?.explanation.key == "kit.brokerKey.removingNowLine")
  }

  @Test func aFirstKeyReplacesNothing() throws {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("broker-v1.replace-pending.json"))
      as? [String: Any])
    var environments = try #require(object["environments"] as? [[String: Any]])
    environments[0]["active"] = NSNull()
    object["environments"] = environments
    let document = try Wire.decoder().decode(BrokerV1.self, from: JSONSerialization.data(withJSONObject: object))
    let rows = BrokerKeyCard(document, running: Self.paper).rows
    #expect(rows.map(\.state) == [.missing, .atRestart(replaces: false)])
    #expect(rows.last?.explanation.key == "kit.brokerKey.firstAtRestartLine")
  }

  @Test func aNewKeyReplacesOnlyOneTheBotTradesWith() throws {
    let refused = try Self.card(key: ["state": "refused"], change: [:]).rows
    #expect(refused.map(\.state) == [.refused(nil), .atRestart(replaces: false)])
    let quiet = try Self.card(key: ["state": "checking"], change: [:]).rows
    #expect(quiet.map(\.state) == [.noAnswer, .atRestart(replaces: true)])
    let idle = try Self.card(key: ["state": "checking"], change: [:], running: Self.live).rows
    #expect(idle.map(\.state) == [.notChecked, .atRestart(replaces: false)])
    let liveOff = try Self.card(key: [:], change: [:], realMoney: true).rows
    #expect(liveOff.map(\.state) == [.checked, .atRestart(replaces: false)])
  }

  @Test func aRefusedRemovalLeavesTheKeyWorking() throws {
    let card = try Self.card(key: [:], change: ["kind": "remove_now", "state": "refused"])
    #expect(card.rows.map(\.state) == [.working])
  }

  @Test func aKeyWithoutAnswersDiffersFromOneNeverTried() throws {
    let key = ["state": "checking"]
    #expect(try Self.card(key: key).rows.map(\.state) == [.noAnswer])
    #expect(try Self.card(key: key, running: Self.live).rows.map(\.state) == [.notChecked])
  }

  @Test func aRefusedKeyAlarmsAndAnUnknownStateDoesNot() throws {
    let refused = try Self.card(key: ["state": "refused"]).rows
    #expect(refused.map(\.state) == [.refused(nil)])
    #expect(refused.map(\.alarms) == [true])
    let other = try Self.card(key: ["state": "from-a-newer-bot"]).rows
    #expect(other.map(\.state) == [.other])
    #expect(other.map(\.alarms) == [false])
  }
}
