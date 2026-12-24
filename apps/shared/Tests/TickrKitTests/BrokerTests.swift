import Foundation
import Testing
@testable import TickrKit

/// broker-v1 and the command kinds: a value from a newer bot reads as `other`, never failing the
/// whole read.
@Suite struct BrokerTests {
  @Test func readsTheFixtures() throws {
    let broker = try Wire.decoder().decode(BrokerV1.self, from: fixture("broker-v1.json"))
    let paper = try #require(broker.environments.first { !$0.realMoney })
    #expect(paper.liveReady == nil && paper.liveOn == nil)
    let live = try #require(broker.environments.first { $0.realMoney })
    #expect(live.liveReady == true && live.liveOn == false)
    #expect(live.active?.state == .working)
    let pending = try Wire.decoder().decode(BrokerV1.self, from: fixture("broker-v1.replace-pending.json"))
    #expect(pending.environments.first?.change?.kind == .replace)
    #expect(pending.environments.first?.change?.state == .restartPending)
  }

  @Test func unknownStatesAndKindsReadAsOther() throws {
    let json = Data("""
      {"environments": [{"environment": "x", "real_money": true,
        "active": {"key_last4": "AAAA", "account_label": "••••1", "generation": 1, "checked_at": null,
          "state": "frozen", "cause": null, "cause_codes": []},
        "change": {"kind": "rotate", "state": "queued", "key_last4": null, "account_label": null,
          "requested_at": "2026-11-16T14:57:00.123Z", "cause": null, "cause_codes": []},
        "live_ready": false, "live_on": false, "live_state": "frozen", "limits_to_confirm": false}], "api_version": 1}
      """.utf8)
    let broker = try Wire.decoder().decode(BrokerV1.self, from: json)
    #expect(broker.environments.first?.liveState == .other)
    #expect(broker.environments.first?.active?.state == .other)
    #expect(broker.environments.first?.change?.kind == .other)
    #expect(broker.environments.first?.change?.state == .other)
    let kind = try Wire.decoder().decode(CommandKind.self, from: Data("\"rebalance\"".utf8))
    #expect(kind == .other)
  }

  @Test func unknownPurposeOfAConfirmationReadsAsOther() throws {
    let known = try #require(String(data: fixture("live-intent-v1.json"), encoding: .utf8))
    let newer = known.replacing("\"confirms\": \"live_on\"", with: "\"confirms\": \"live_pause\"")
    #expect(newer != known)
    #expect(try Wire.decoder().decode(LiveIntentV1.self, from: Data(newer.utf8)).confirms == .other)
  }

  @Test func liveCommandsCarryTheirKeyGeneration() throws {
    let accepted = try Wire.decoder().decode(CommandAcceptedV1.self, from: fixture("command-accepted-v1.live-on.json"))
    #expect(accepted.command.kind == .liveOn)
    #expect(accepted.command.generation == 3)
  }
}
