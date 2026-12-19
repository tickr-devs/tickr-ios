import CoreGraphics
import Foundation
import Testing
@testable import Tickr
import TickrDesign
import TickrKit

/// The backup row of Settings → Jobs is green only when a good backup exists and no failure is
/// newer.
@MainActor
@Suite struct SettingsLogicTests {
  private static let earlier = "2026-11-16T13:00:00.000Z"
  private static let later = "2026-11-16T14:00:00.000Z"

  private func job(last: String?, failed: String?) throws -> BackupJobV1 {
    try decode(BackupJobV1.self, [
      "last_at": last ?? NSNull(),
      "last_failed_at": failed ?? NSNull(),
      "last_failed_error": failed == nil ? NSNull() : "disk full",
      "cause": NSNull(),
    ] as [String: Any])
  }

  @Test func noBackupYetIsNeutral() throws {
    #expect(JobsSection.backupTone(try job(last: nil, failed: nil)) == .neutral)
  }

  @Test func goodBackupIsGreen() throws {
    #expect(JobsSection.backupTone(try job(last: Self.later, failed: Self.earlier)) == .profit)
    #expect(JobsSection.backupTone(try job(last: Self.later, failed: nil)) == .profit)
  }

  @Test func newerFailureIsRed() throws {
    #expect(JobsSection.backupTone(try job(last: Self.earlier, failed: Self.later)) == .loss)
    #expect(JobsSection.backupTone(try job(last: nil, failed: Self.later)) == .loss)
  }

  @Test func fixtureBackupIsGreen() throws {
    let jobs = try fixture(JobsV1.self, "jobs-v1.json")
    #expect(JobsSection.backupTone(jobs.backup) == .profit)
  }
}

/// The session bar's times: each under its place on the bar, inside the width, and a time that
/// would touch the one before it goes down a line.
@MainActor
@Suite struct SessionTimeMarksTests {
  /// The day's four times at 04:00, 09:30, 16:00 and 20:00 on a 04:00 to 20:00 bar.
  let shares = [0, 5.5 / 16, 12.0 / 16, 1]

  @Test("Small labels fit on one line, each centred under its share and kept inside the width")
  func oneLine() {
    let sizes = Array(repeating: CGSize(width: 40, height: 14), count: 4)
    let places = SessionTimeMarks.placements(width: 320, sizes: sizes, shares: shares)
    #expect(places.map(\.line) == [0, 0, 0, 0])
    #expect(places[0].x == 0)
    let regularOpen: CGFloat = 320 * 5.5 / 16 - 20
    #expect(places[1].x == regularOpen)
    // Typed: inside #expect a bare `320 - 40` is decomposed as an Int and never equals a CGFloat.
    let trailing: CGFloat = 320 - 40
    #expect(places[3].x == trailing)
    #expect(SessionTimeMarks.height(places, sizes: sizes) == 14)
  }

  @Test("At large sizes 09:30 would touch 04:00, so it goes to the second line, and the height counts both")
  func secondLine() {
    // 04:00 ends at 100; 09:30, centred at 110, starts at 60.
    let sizes = Array(repeating: CGSize(width: 100, height: 40), count: 4)
    let places = SessionTimeMarks.placements(width: 320, sizes: sizes, shares: shares)
    #expect(places.map(\.line) == [0, 1, 0, 1])
    let twoLines: CGFloat = 40 * 2 + SessionTimeMarks.gap
    #expect(SessionTimeMarks.height(places, sizes: sizes) == twoLines)
  }

  @Test("The last label ends at the trailing edge, never past it")
  func insideTrailingEdge() {
    let sizes = [CGSize(width: 30, height: 14), CGSize(width: 60, height: 14)]
    let places = SessionTimeMarks.placements(width: 200, sizes: sizes, shares: [0, 1])
    let edge: CGFloat = 200
    #expect(places[1].x + 60 == edge)
  }
}
