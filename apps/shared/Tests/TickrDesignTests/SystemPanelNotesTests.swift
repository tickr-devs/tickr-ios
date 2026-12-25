import Foundation
import Testing
@testable import TickrDesign
import TickrKit

/// The System card's notes appear only on rows that need a look (mockup v134): an all-good card is
/// values only, a card with problems says what is wrong under each such row.
@Suite struct SystemPanelNotesTests {
  /// The contract fixtures (tests/api/fixtures) from this file's place in the repository.
  static let fixtures = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // TickrDesignTests
    .deletingLastPathComponent()  // Tests
    .deletingLastPathComponent()  // shared
    .deletingLastPathComponent()  // apps
    .deletingLastPathComponent()  // repository root
    .appendingPathComponent("tests/api/fixtures")

  func system(_ name: String) throws -> SystemV1 {
    try Wire.decoder().decode(SystemV1.self, from: Data(contentsOf: Self.fixtures.appendingPathComponent(name)))
  }

  @Test func allGoodRowsHaveNoNotes() throws {
    let system = try system("system-v1.json")
    #expect(SystemPanel.linkNote(system.brokerLink, SystemCard.link(system, silent: false), silent: false) == nil)
    #expect(SystemPanel.morningNote(system.morningCheck, SystemCard.morningCheck(system)) == nil)
  }

  @Test func rowsNeedingALookSayWhy() throws {
    let system = try system("system-v1.attention.json")
    // A stale link blocks entries, and today's failed check stops the start.
    #expect(SystemPanel.linkNote(system.brokerLink, SystemCard.link(system, silent: false), silent: false) != nil)
    #expect(SystemPanel.morningNote(system.morningCheck, SystemCard.morningCheck(system)) != nil)
  }

  @Test func theLinkOfASilentBotSaysWhy() throws {
    let system = try system("system-v1.json")
    #expect(SystemPanel.linkNote(system.brokerLink, .unknown, silent: true) != nil)
  }

  @Test func aJobNewerThanTheAppIsNotNamed() throws {
    let text = try #require(String(data: Data(contentsOf: Self.fixtures.appendingPathComponent("system-v1.json")),
      encoding: .utf8)).replacingOccurrences(of: #""job": "preflight""#, with: #""job": "evening""#)
    let check = try #require(Wire.decoder().decode(SystemV1.self, from: Data(text.utf8)).morningCheck)
    #expect(SystemPanel.ranBy(check)
      == SystemText.ranByOtherJob(DayText.day(check.day), ClockText.minutes(check.startedAt.date)))
  }

  @Test func aChannelCauseNewerThanTheAppReadsAsOther() throws {
    let answer = Data(#"{"channel": "push", "configured": false, "cause": "paused"}"#.utf8)
    let channel = try Wire.decoder().decode(AlertChannelV1.self, from: answer)
    #expect(channel.health == .unknown)
    #expect(channel.state == AlertChannelCause.otherTitle)
  }
}
