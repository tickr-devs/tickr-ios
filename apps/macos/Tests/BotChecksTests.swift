import Foundation
import Testing
import TickrDesign
@testable import TickrKit
@testable import TickrScreens

@Suite("The Bot card's status line over its safety checks")
@MainActor
struct BotChecksTests {
  private func check(_ id: BotCheck.Kind, _ tone: Tone) -> BotCheck {
    BotCheck(id: id, label: L10n.Safety.brokerStops, value: String(), tone: tone)
  }

  @Test("Every check passing (calm neutral ones too) counts them all and leads with none")
  func allPass() {
    let summary = BotChecks.summary([check(.reconcile, .profit), check(.stops, .neutral), check(.stream, .neutral),
      check(.read, .profit)])
    #expect(summary == BotChecks.Summary(passed: 4, total: 4, worst: nil))
  }

  @Test("A loss leads before an earlier warning; both count as failing")
  func lossLeads() {
    let summary = BotChecks.summary([check(.reconcile, .warning), check(.stops, .loss), check(.read, .profit)])
    #expect(summary == BotChecks.Summary(passed: 1, total: 3, worst: .stops))
  }

  @Test("Without a loss the first warning leads")
  func firstWarning() {
    let summary = BotChecks.summary([check(.reconcile, .profit), check(.stream, .warning), check(.read, .warning)])
    #expect(summary.worst == .stream)
    #expect(summary.passed == 1)
  }

  @Test("Pause and Stop share one line only with no position open")
  func sharedStopsLine() throws {
    let flat = try fixture(StatusResponseV1.self, "status-response-v1.minimal.json").status
    let open = try fixture(StatusResponseV1.self, "status-response-v1.json").status
    #expect(flat?.positions.isEmpty == true && open?.positions.isEmpty == false)
    #expect(BotControls.sharesLine(.entriesAndStop, entries: .pauseEntries, flat))
    #expect(!BotControls.sharesLine(.entriesAndStop, entries: .pauseEntries, open))
    #expect(!BotControls.sharesLine(.entriesAndStop, entries: .resumeEntries, flat))
    #expect(!BotControls.sharesLine(.stop, entries: .pauseEntries, flat))
    #expect(!BotControls.sharesLine(.entriesAndStop, entries: .pauseEntries, nil))
  }

  @Test("A position or order the bot did not place fails the foreign check; without one it passes")
  func foreignFence() throws {
    let status = try fixture(StatusV1.self, "status-v1.example.json")
    let now = status.writtenAt.date
    let foreign = try #require(BotChecks.checks(status, limits: nil, now: now).first { $0.id == .foreign })
    #expect(foreign.tone == .loss)
    let url = fixturesDir.appendingPathComponent("status-v1.example.json")
    var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    json["fences"] = [Any]()
    let clean = try Wire.decoder().decode(StatusV1.self, from: JSONSerialization.data(withJSONObject: json))
    let none = try #require(BotChecks.checks(clean, limits: nil, now: now).first { $0.id == .foreign })
    #expect(none.tone == .profit)
  }

  @Test("A silent bot's age reads as TickrKit's Elapsed, never below zero")
  func silence() {
    let written = Date(timeIntervalSince1970: 0)
    #expect(BotChecks.silence(since: written, now: written.addingTimeInterval(47)) == Elapsed.text(seconds: 47))
    #expect(BotChecks.silence(since: written, now: written.addingTimeInterval(-5)) == Elapsed.text(seconds: 0))
  }

  @Test("The Bot pill is grey on a recorded day, whatever the state; live it says running or paused in colour")
  func recordedDayPillIsGrey() {
    for running in [true, false] {
      for held in [true, false] {
        #expect(BotPill.tone(running: running, held: held, live: false) == .neutral)
      }
    }
    #expect(BotPill.tone(running: true, held: false, live: true) == .accent)
    #expect(BotPill.tone(running: true, held: true, live: true) == .warning)
    #expect(BotPill.tone(running: false, held: false, live: true) == .neutral)
  }
}
