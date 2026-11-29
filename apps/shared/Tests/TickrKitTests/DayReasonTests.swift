import Foundation
import Testing
@testable import TickrKit

@Suite("A not-clean day's causes in plain words (board DayReasons)")
struct DayReasonTests {
  func days() throws -> [DaySummary] {
    try Wire.decoder().decode(DaysV1.self, from: fixture("days-v1.json")).days
  }

  @Test("One plain line per cause, in the bot's order, with its text and journal rows kept for Details")
  func listsEachCause() throws {
    let dirty = try #require(try days().first { $0.clean.verdict == .notClean })
    let reasons = DayReason.list(dirty.clean)
    #expect(reasons.count == dirty.clean.causes.count)
    for (reason, cause) in zip(reasons, dirty.clean.causes) {
      #expect(reason.kind == cause.kind)
      #expect(reason.title == String(localized: DayReason.title(cause.kind, count: cause.count)))
      #expect(reason.hint == String(localized: DayReason.hint(cause.kind, count: cause.count)))
      #expect(!reason.title.contains(cause.text))
      #expect(reason.raw == ApiText.prose(cause.textCodes, text: cause.text))
      #expect(reason.journalSeqs == cause.journalSeqs)
    }
    #expect(dirty.clean.needsLookTitle == String(localized: L10n.needsLook(dirty.clean.causes.count)))
  }

  @Test("A clean or unknown day has no causes to list")
  func onlyNotClean() throws {
    for day in try days() where day.clean.verdict != .notClean {
      #expect(DayReason.list(day.clean).isEmpty)
    }
  }

  @Test("A kind from a newer bot reads as Other reason, never a failed read")
  func unknownKind() throws {
    let json = Data(#"{"kind": "brand_new_kind", "text": "x", "journal_seqs": [7], "text_codes": []}"#.utf8)
    let cause = try Wire.decoder().decode(CleanCause.self, from: json)
    #expect(cause.kind == .other)
    #expect(String(localized: DayReason.title(.other)) == String(localized: L10n.dayReasonOther))
  }

  @Test("Every kind has its own title and hint")
  func everyKindWorded() {
    let titles = Set(CleanCauseKind.allCases.map { String(localized: DayReason.title($0)) })
    let hints = Set(CleanCauseKind.allCases.map { String(localized: DayReason.hint($0)) })
    #expect(titles.count == CleanCauseKind.allCases.count)
    #expect(hints.count == CleanCauseKind.allCases.count)
  }

  @Test("Journal rows read as one line; none, no line")
  func journalLine() throws {
    let one = try #require(DayReason.list(notClean(seqs: [18102])).first)
    #expect(one.journalLine == String(localized: L10n.dayReasonJournalRow("18102")))
    let none = try #require(DayReason.list(notClean(seqs: [])).first)
    #expect(none.journalLine == nil)
  }

  @Test("The bot's count reads into the words: orders unresolved, passes that differed, trades left open")
  func counts() throws {
    func reason(_ kind: String, _ count: Int?) throws -> DayReason {
      try #require(DayReason.list(notClean(seqs: [1], kind: kind, count: count)).first)
    }
    #expect(try reason("unknown_order_outcome", 2).title == String(localized: L10n.dayReasonUnknownOrders(2)))
    #expect(try reason("unknown_order_outcome", nil).title == String(localized: L10n.dayReasonUnknownOrder))
    #expect(try reason("reconcile_mismatch", 3).title == String(localized: L10n.dayReasonMismatches(3)))
    // One pass adds nothing to "Records and the broker differed".
    #expect(try reason("reconcile_mismatch", 1).title == String(localized: L10n.dayReasonMismatch))
    #expect(try reason("day_end_not_clean", 2).hint == String(localized: L10n.dayReasonDayEndOpen(2)))
    // A day-end cause with no open trade is never "0 trades were still open".
    #expect(try reason("day_end_not_clean", 0).hint == String(localized: L10n.dayReasonDayEndDisagreeHint))
    #expect(try reason("day_end_not_clean", nil).hint == String(localized: L10n.dayReasonDayEndHint))
    #expect(try reason("safety_exit", 4).title == String(localized: L10n.dayReasonSafetyExit))
  }

  private func notClean(seqs: [Int], kind: String = "reconcile_mismatch", count: Int? = nil) throws -> CleanDay {
    let seqText = seqs.map(String.init).joined(separator: ",")
    let countText = count.map(String.init) ?? "null"
    let json = #"{"verdict": "not_clean", "cause": null, "causes": [{"kind": "\#(kind)", "text": "t", "count": \#(countText), "#
      + #""journal_seqs": [\#(seqText)], "text_codes": []}], "reconcile_rows": 1, "first_reconcile_at": null, "#
      + #""last_reconcile_at": null, "day_end_seq": null, "cause_codes": []}"#
    return try Wire.decoder().decode(CleanDay.self, from: Data(json.utf8))
  }
}
