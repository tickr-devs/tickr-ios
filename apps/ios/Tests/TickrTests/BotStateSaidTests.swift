import Foundation
import Testing
@testable import Tickr
import TickrDesign
import TickrKit

/// What the Settings card's bot row says: the state the bot reported while it still holds.
@Suite struct BotStateSaidTests {
  static func status(_ state: String = "running", paused: Bool = false) throws -> StatusV1 {
    var object = try fixtureObject("status-v1.example.json")
    object["bot_state"] = state
    object["entry_stop"] = paused
    return try decode(StatusV1.self, object)
  }

  private static func title(_ state: BotState) -> String { String(localized: state.title).sentence }

  @Test("A running bot that is heard: green, amber with entries paused")
  func running() throws {
    #expect(BotStateSaid.of(try Self.status(), run: .running, fresh: true)
      == BotStateSaid(title: Self.title(.running), tone: .profit))
    #expect(BotStateSaid.of(try Self.status(paused: true), run: .running, fresh: true)
      == BotStateSaid(title: Self.title(.running), tone: .warning))
  }

  @Test("A bot nobody hears from now is not called running", arguments: [BotRun.silent(start: nil), nil])
  func silent(run: BotRun?) throws {
    #expect(BotStateSaid.of(try Self.status(), run: run, fresh: false)
      == BotStateSaid(title: String(localized: L10n.Settings.notReported), tone: .warning))
  }

  @Test("Off by its schedule: said calmly, though its last status is old")
  func calm() throws {
    let run = BotRun.off(start: .now, end: .now, weekend: false)
    #expect(BotStateSaid.of(try Self.status(), run: run, fresh: false)
      == BotStateSaid(title: try #require(run.shortText), tone: .neutral))
  }

  @Test("A stopped bot writes no more statuses: its last one holds", arguments: [true, false])
  func stopped(fresh: Bool) throws {
    #expect(BotStateSaid.of(try Self.status("stopped"), run: .silent(start: nil), fresh: fresh)
      == BotStateSaid(title: Self.title(.stopped), tone: .neutral))
  }
}

/// What Settings' menu says of the bot in a word, beside "Status and control".
@Suite struct SettingsStatusTests {
  private static func word(
    _ status: StatusV1?, link: BotLink = .connected, run: BotRun? = .running, fresh: Bool = true
  ) -> SettingsStatus {
    SettingsStatus.of(status, link: link, run: run, fresh: fresh)
  }

  private static func said(_ word: LocalizedStringResource, _ tone: Tone) -> SettingsStatus {
    SettingsStatus(word: String(localized: word), tone: tone)
  }

  @Test("A running bot is green; entries held are said instead, in amber")
  func running() throws {
    #expect(Self.word(try BotStateSaidTests.status()) == Self.said(BotState.running.title, .profit))
    #expect(Self.word(try BotStateSaidTests.status(paused: true)) == Self.said(L10n.Settings.entriesPaused, .warning))
    var refused = try fixtureObject("status-v1.example.json")
    refused["bot_state"] = "running"
    refused["fences"] = [["kind": "stops-refused", "since": "2026-11-16T15:00:00.123Z", "text": "3 in a row",
      "code": "stops_refused", "params": ["broker": "Some Broker", "trades": "3"]] as [String: Any]]
    #expect(Self.word(try decode(StatusV1.self, refused)) == Self.said(L10n.Settings.entriesBlocked, .warning))
  }

  @Test("A bot nobody hears from now is not called running")
  func silent() throws {
    #expect(Self.word(try BotStateSaidTests.status(), run: .silent(start: nil), fresh: false)
      == Self.said(L10n.Settings.notReported, .warning))
  }

  @Test("Off by its schedule is calm; stopped otherwise is amber")
  func stopped() throws {
    let off = BotRun.off(start: .now, end: .now, weekend: false)
    #expect(Self.word(try BotStateSaidTests.status(), run: off, fresh: false)
      == SettingsStatus(word: try #require(off.shortText), tone: .neutral))
    #expect(Self.word(try BotStateSaidTests.status("stopped"), run: off) == Self.said(BotState.stopped.title, .neutral))
    #expect(Self.word(try BotStateSaidTests.status("stopped")) == Self.said(BotState.stopped.title, .warning))
  }

  @Test("A broken link is said before the last status")
  func link() throws {
    let lost = BotLink(text: L10n.Settings.notReachable, tone: .loss)
    #expect(Self.word(try BotStateSaidTests.status(), link: lost) == Self.said(L10n.Settings.notReachable, .loss))
    #expect(Self.word(nil, link: .notCurrent) == Self.said(L10n.Settings.notCurrent, .warning))
  }
}
