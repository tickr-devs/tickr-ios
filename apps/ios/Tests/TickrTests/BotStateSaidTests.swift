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

/// The bot sheet's heading agrees with the bot's row behind it.
@Suite struct BotSheetHeadingTests {
  private static func text(_ heading: BotSheetHeading) -> String { String(localized: heading.title) }

  @Test("A bot that is heard: its state, and its entries when they are held")
  func heard() throws {
    let state = String(localized: BotState.running.title)
    let running = BotSheetHeading.of(try BotStateSaidTests.status(), run: .running, fresh: true)
    #expect(Self.text(running) == String(localized: L10n.Control.state(state)))
    #expect(running.tone == .accent && running.live)
    let paused = BotSheetHeading.of(try BotStateSaidTests.status(paused: true), run: .running, fresh: true)
    #expect(Self.text(paused) == String(localized: L10n.Control.statePaused(state)))
    #expect(paused.tone == .warning && paused.live)
  }

  @Test("A bot nobody hears from now is not called running, nor its entries paused", arguments: [true, false])
  func unheard(paused: Bool) throws {
    let status = try BotStateSaidTests.status(paused: paused)
    let heading = BotSheetHeading.of(status, run: .silent(start: nil), fresh: false)
    let row = BotStateSaid.of(status, run: .silent(start: nil), fresh: false)
    #expect(Self.text(heading) == String(localized: L10n.Control.state(row.title)))
    #expect(heading.tone == row.tone && !heading.live)
  }

  @Test("Off by its schedule, or just starting, is said calmly, and the bot is named once")
  func calm() throws {
    let status = try BotStateSaidTests.status()
    let off = BotRun.off(start: .now, end: .now, weekend: false)
    let until = try #require(off.shortText)
    let resting = BotSheetHeading.of(status, run: off, fresh: false)
    #expect(Self.text(resting) == String(localized: L10n.Control.state(until)))
    #expect(resting.tone == .neutral && !resting.live)
    let starting = BotSheetHeading.of(status, run: .starting(start: .now), fresh: false)
    #expect(Self.text(starting) == String(localized: L10n.Control.state(String(localized: BotState.starting.title))))
    #expect(starting.tone == .neutral && !starting.live)
  }

  @Test("A stopped bot's last status holds; without any status the state is unknown")
  func stoppedAndUnknown() throws {
    let stopped = BotSheetHeading.of(try BotStateSaidTests.status("stopped"), run: nil, fresh: false)
    #expect(Self.text(stopped) == String(localized: L10n.Control.state(String(localized: BotState.stopped.title))))
    #expect(stopped.tone == .neutral && !stopped.live)
    let unknown = BotSheetHeading.of(nil, run: nil, fresh: false)
    #expect(Self.text(unknown) == String(localized: L10n.Control.unknown))
    #expect(!unknown.live)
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
