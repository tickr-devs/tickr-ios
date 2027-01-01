import Foundation
import Testing
import TickrDesign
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

  @Test("The bot's line says reconnecting while the app is at it by itself, as the status line does")
  func linkWords() {
    #expect(StatusSettings.words(.connected).tone == .profit)
    let silent = StatusSettings.words(.connected, silent: true)
    #expect(silent.text.key == L10n.Settings.linkNotCurrent.key && silent.tone == .warning)
    #expect(StatusSettings.words(.connecting).tone == .neutral)
    let reconnecting = StatusSettings.words(.reconnecting)
    #expect(reconnecting.text.key == "kit.connection.status.reconnecting" && reconnecting.tone == .warning)
    let lost = StatusSettings.words(.unreachable)
    #expect(lost.text.key == L10n.Settings.notReachable.key && lost.tone == .loss)
  }

  @Test("The Bot pill says of a bot that stopped or is stopping just that, also with its entries paused",
    arguments: [BotState.stopped, .stopping])
  func stoppedBotPill(state: BotState) throws {
    let paused = try status { $0["entry_stop"] = true }
    #expect(BotPill.title(paused) == String(localized: L10n.Common.entriesPaused) && BotPill.hold(paused) == .paused)
    let stopped = try status { object in
      object["entry_stop"] = true
      object["bot_state"] = state.rawValue
    }
    #expect(BotPill.title(stopped) == state.title && BotPill.hold(stopped) == nil)
  }

  @Test("New entries are off with the gate closed, paused by the entry-stop, else allowed")
  func newEntries() throws {
    #expect(NewEntries.of(try status { _ in }, stands: true) == .allowed)
    #expect(NewEntries.of(try status { $0["entry_stop"] = true }, stands: true) == .paused)
    let refused = try status { $0["fences"] = [Self.stopsRefused] }
    #expect(NewEntries.of(refused, stands: true) == .blocked)
    #expect(BotPill.title(refused) == String(localized: L10n.Common.entriesBlocked))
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

  @Test("The broker check names the next read only for a bot that answers, and never says that a silent one is off")
  func nextBrokerRead() {
    let time = Date(timeIntervalSince1970: 0)
    func read(
      _ planned: Date?, answered: Bool = true, heard: Bool = false, silent: Bool = false, readFailed: Bool = false,
      jobsFailed: Bool = false
    ) -> NextBrokerRead {
      NextBrokerRead(planned: planned, answered: answered, heard: heard, silent: silent, readFailed: readFailed,
        jobsFailed: jobsFailed)
    }
    #expect(read(time, heard: true) == .at(time))
    #expect(read(time, heard: true, jobsFailed: true) == .at(time))
    #expect(read(nil, heard: true) == .none)
    #expect(read(nil, heard: true, jobsFailed: true) == .unread)
    #expect(read(time, silent: true) == .silent)
    #expect(read(nil, silent: true, jobsFailed: true) == .silent)
    #expect(read(time, readFailed: true) == .unread)
    #expect(read(time) == .none, "off by its schedule")
    #expect(read(nil, answered: false) == .reading, "nothing read yet")
    #expect(read(nil, answered: false, heard: true) == .reading, "the status came before the jobs")
    #expect(read(nil, answered: false, heard: true, jobsFailed: true) == .unread)
    #expect(NextBrokerRead.silent.time == nil)
  }

  @Test("Resume entries is offered while they are paused or stopped after refused stops, else Pause")
  func pauseOrResume() throws {
    #expect(AppModel.pauseAction(try status { $0["fences"] = [Self.stopsRefused] }) == .resumeEntries)
    #expect(AppModel.pauseAction(try status { $0["entry_stop"] = true }) == .resumeEntries)
    #expect(AppModel.pauseAction(try status { _ in }) == .pauseEntries)
    #expect(AppModel.pauseAction(nil) == .pauseEntries)
  }

  /// The bot's own stop after the broker refused the stops of three trades in a row.
  private static let stopsRefused: [String: Any] = ["kind": "stops-refused", "since": "2026-11-16T15:00:00.123Z",
    "text": "3 in a row", "code": "stops_refused", "params": ["broker": "Some Broker", "trades": "3"]]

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

  @Test("Every Settings page has a row in the list, or opens from one that has")
  func everyPageIsReachable() {
    #expect(Set(SettingsTab.rows).count == SettingsTab.rows.count)
    for tab in SettingsTab.allCases {
      #expect(SettingsTab.rows.contains(tab.parent ?? tab), "\(tab)")
    }
  }

  @Test("Without an account Settings has the account and this app; the bot's pages lead to the account's")
  func guestPages() {
    #expect(SettingsTab.guestRows == [.account, .app])
    for tab in SettingsTab.allCases {
      #expect(tab.shown(guest: false) == tab, "\(tab)")
      #expect(tab.shown(guest: true) == (tab == .app ? .app : .account), "\(tab)")
    }
  }
}

/// What Settings reads.
@MainActor
@Suite struct SettingsReadsTests {
  @Test("Without an account Settings reads the demo day only, also where an ended session's address is left")
  func guestReads() {
    let ended = APIClient.Endpoint(baseURL: BotAddress.url, signedIn: true)
    let demo = APIClient.Endpoint(baseURL: DemoDay.address)
    #expect(SettingsPages.read(ended, signedOut: true) == nil)
    #expect(SettingsPages.read(demo, signedOut: true) == demo)
    #expect(SettingsPages.read(ended, signedOut: false) == ended)
  }
}

/// The labels above and below the session bar.
@MainActor
@Suite struct StripMarksTests {
  /// 09:30, 15:35 (it ends there) and 16:00 on a 04:00 to 20:00 bar.
  let places: [StripMarks.Place] = [
    .init(share: 5.5 / 16), .init(share: 11.6 / 16, trailing: true), .init(share: 12.0 / 16, inset: Tokens.Space.xs),
  ]

  @Test("On a wide bar the labels share one line, each at its moment")
  func oneLine() {
    let sizes = [80, 130, 80].map { CGSize(width: $0, height: 13) }
    let spots = StripMarks.placements(width: 800, sizes: sizes, places: places)
    #expect(spots.map(\.line) == [0, 0, 0])
    let open: CGFloat = 800 * 5.5 / 16
    #expect(spots[0].x == open)
    let close: CGFloat = 800 * 12 / 16 + Tokens.Space.xs
    #expect(spots[2].x == close)
  }

  @Test("Where two would touch, the later one goes a line further from the bar, never past the edge")
  func secondLine() {
    let sizes = [95, 135, 80].map { CGSize(width: $0, height: 13) }
    let spots = StripMarks.placements(width: 320, sizes: sizes, places: places)
    #expect(spots.map(\.line) == [0, 1, 0])
    #expect(spots.allSatisfy { $0.x >= 0 })
    let edge: CGFloat = 320
    #expect(spots[2].x + sizes[2].width <= edge)
  }

  @Test("A label wrapped to the bar's whole width starts at its edge, and its line is as tall as it is")
  func wrapped() {
    let sizes = [CGSize(width: 80, height: 13), CGSize(width: 120, height: 26), CGSize(width: 80, height: 13)]
    let spots = StripMarks.placements(width: 120, sizes: sizes, places: places)
    #expect(spots.map(\.line) == [0, 1, 2])
    #expect(spots[1].x == 0)
    #expect(StripMarks.lineHeights(spots, sizes: sizes) == [13, 26, 13])
  }
}
