import Foundation
import Testing
import TickrKit
@testable import TickrScreens

/// The Settings window's derived states: the morning check's big line and whether new entries are
/// allowed.
@MainActor
@Suite("Settings states")
struct SettingsStatesTests {
  @Test("The morning check says every check passed, or how many failed of all")
  func morningSummary() throws {
    let passed = try #require(try fixture(SystemV1.self, "system-v1.json").morningCheck)
    #expect(MorningCheckSection.summary(passed).key == "settings.morningAllPassed")
    let failed = try #require(try fixture(SystemV1.self, "system-v1.attention.json").morningCheck)
    #expect(MorningCheckSection.summary(failed).key == "settings.morningFailed")
    #expect(String(localized: MorningCheckSection.summary(failed)) == "Failed: 1 of 2")
  }

  @Test("A failure the record pins on no check says only that it failed")
  func morningFailureWithoutCheck() throws {
    let check = try morningCheck { check in
      check["outcome"] = "failed"
    }
    #expect(MorningCheckSection.summary(check).key == "kit.system.failed")
  }

  @Test("No session and an invalid config say so, whatever the checks")
  func morningOtherOutcomes() throws {
    #expect(MorningCheckSection.summary(try morningCheck { $0["outcome"] = "no-session" }).key == "kit.system.noSession")
    #expect(MorningCheckSection.summary(try morningCheck { $0["outcome"] = "config-invalid" }).key
      == "kit.system.configInvalid")
  }

  @Test("New entries are off with the gate closed, paused by the entry-stop, else allowed")
  func newEntries() throws {
    #expect(NewEntries.of(try status { _ in }, stands: true) == .allowed)
    #expect(NewEntries.of(try status { $0["entry_stop"] = true }, stands: true) == .paused)
    let closed = try status { object in
      var gate = object["trading_gate"] as? [String: Any] ?? [:]
      gate["open"] = false
      object["trading_gate"] = gate
      object["entry_stop"] = true
    }
    #expect(NewEntries.of(closed, stands: true) == .off)
  }

  @Test("A silent bot's last status allows nothing, and a stopped bot opens nothing")
  func newEntriesWithoutABot() throws {
    #expect(NewEntries.of(try status { _ in }, stands: false) == .unknown)
    #expect(NewEntries.of(try status { $0["bot_state"] = "stopped" }, stands: true) == .off)
  }

  @Test("The Risk screen's entries: a silent bot's last status is unknown, a rest by the schedule waits")
  func entryGate() throws {
    let open = try status { $0["entry_block"] = NSNull() }
    #expect(RiskEntryGate(open, stands: true, rests: false) == .allowed)
    #expect(RiskEntryGate(open, stands: false, rests: false) == .unknown)
    #expect(RiskEntryGate(open, stands: false, rests: true) == .waiting)
    #expect(RiskEntryGate(nil, stands: false, rests: false) == .unknown)
    // What needs the operator holds until a status says otherwise.
    for stands in [true, false] {
      #expect(RiskEntryGate(try status { $0["entry_stop"] = true }, stands: stands, rests: false) == .paused)
      #expect(RiskEntryGate(try status { $0["bot_state"] = "stopped" }, stands: stands, rests: false) == .blocked)
    }
  }

  @Test("A pause is said as one, calm words in amber; a stopped bot or a closed gate still comes before it")
  func entryGatePaused() throws {
    let stopped = try status { $0["entry_stop"] = true; $0["bot_state"] = "stopped" }
    let closed = try status { object in
      var gate = object["trading_gate"] as? [String: Any] ?? [:]
      gate["open"] = false
      object["trading_gate"] = gate
      object["entry_stop"] = true
    }
    #expect(RiskEntryGate(stopped, stands: true, rests: false) == .blocked)
    #expect(RiskEntryGate(closed, stands: true, rests: false) == .blocked)
    #expect(RiskEntryGate.paused.tone == .warning)
    #expect(String(localized: RiskEntryGate.paused.entriesTitle) == String(localized: L10n.Risk.entriesPaused))
    #expect(String(localized: RiskEntryGate.paused.entriesTitle) != String(localized: L10n.Risk.entriesBlocked))
  }

  @Test("The broker check: a match counts only while both reads are of now, a mismatch until a read says otherwise")
  func brokerVerdict() {
    #expect(BrokerVerdict(matches: true, stands: true) == .matches)
    #expect(BrokerVerdict(matches: true, stands: false) == .unknown)
    #expect(BrokerVerdict(matches: false, stands: true) == .mismatch)
    #expect(BrokerVerdict(matches: false, stands: false) == .mismatch)
  }

  /// The passing morning check of `system-v1.json`, changed by `edit`.
  private func morningCheck(_ edit: (inout [String: Any]) -> Void) throws -> MorningCheckV1 {
    var object = try json("system-v1.json")
    var check = try #require(object["morning_check"] as? [String: Any])
    edit(&check)
    object["morning_check"] = check
    let system = try Wire.decoder().decode(SystemV1.self, from: JSONSerialization.data(withJSONObject: object))
    return try #require(system.morningCheck)
  }

  /// The example status, changed by `edit`.
  private func status(_ edit: (inout [String: Any]) -> Void) throws -> StatusV1 {
    var object = try json("status-v1.example.json")
    edit(&object)
    return try Wire.decoder().decode(StatusV1.self, from: JSONSerialization.data(withJSONObject: object))
  }

  private func json(_ name: String) throws -> [String: Any] {
    try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: fixturesDir.appendingPathComponent(name)))
      as? [String: Any])
  }
}
