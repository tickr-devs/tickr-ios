import Foundation
import Testing
@testable import Tickr
import TickrDesign
import TickrKit

/// What the Settings card's bot row says: the state the bot reported while it still holds.
@Suite struct BotStateSaidTests {
  private static func status(_ state: String = "running", paused: Bool = false) throws -> StatusV1 {
    var object = try fixtureObject("status-v1.example.json")
    object["bot_state"] = state
    object["entry_stop"] = paused
    return try decode(StatusV1.self, object)
  }

  private static func title(_ state: BotState) -> String {
    BotStateSaid.sentenceCase(String(localized: state.title))
  }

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

  @Test("A state of two words has one large letter", arguments: zip(["en marcha", "running", ""], ["En marcha", "Running", ""]))
  func sentenceCase(words: String, title: String) {
    #expect(BotStateSaid.sentenceCase(words) == title)
  }
}
