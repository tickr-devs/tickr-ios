import Foundation
import Testing
@testable import TickrKit

@Suite("A not-clean day's causes in plain words (board DayReasons)")
struct DayReasonTests {
  func days() throws -> [DaySummary] {
    try Wire.decoder().decode(DaysV1.self, from: fixture("days-v1.json")).days
  }

  @Test("One plain line per cause, in the bot's order, never the bot's own text")
  func listsEachCause() throws {
    let dirty = try #require(try days().first { $0.clean.verdict == .notClean })
    let reasons = DayReason.list(dirty.clean)
    #expect(reasons.count == dirty.clean.causes.count)
    for (reason, cause) in zip(reasons, dirty.clean.causes) {
      #expect(reason.kind == cause.kind)
      #expect(reason.title == String(localized: DayReason.title(cause.kind, count: cause.count)))
      #expect(reason.hint == String(localized: DayReason.hint(cause.kind, count: cause.count)))
      #expect(!reason.title.contains(cause.text) && !reason.hint.contains(cause.text))
    }
    #expect(dirty.clean.needsLookTitle == String(localized: L10n.needsLook(dirty.clean.causes.count)))
    #expect(DayReason.link(dirty.clean) == String(localized: L10n.needsLookLink(dirty.clean.causes.count)))
  }

  @Test("A cause's facts: its symbols, when, how many times and how long entries were paused")
  func facts() throws {
    let reason = try #require(DayReason.list(try notClean(seqs: [1], count: 3, facts: Self.mismatchFacts)).first)
    let values = Dictionary(uniqueKeysWithValues: reason.facts.map { ($0.label, $0.value) })
    #expect(values[String(localized: L10n.dayReasonSymbols)] == ["ABCD", "KLMN"].formatted(.list(type: .and, width: .narrow)))
    #expect(values[String(localized: L10n.dayReasonWhen)] == String(localized: L10n.dayReasonBetween("11:02", "11:41")))
    #expect(values[String(localized: L10n.dayReasonTimes)] == 2.formatted())
    #expect(values[String(localized: L10n.dayReasonPaused)] == Elapsed.text(seconds: 240))
    #expect(reason.occurrences.map(\.time) == ["11:02", "11:41"])
    #expect(reason.occurrences.map(\.symbol) == ["ABCD", "KLMN"])
    #expect(reason.occurrences[0].until == String(localized: L10n.dayReasonUntil("11:04")))
    #expect(reason.occurrences[1].until == nil)
  }

  @Test("One time only reads as that time, never a range of one")
  func oneTime() throws {
    let once = #""first_at": "2026-11-12T16:02:00.000Z", "last_at": "2026-11-12T16:02:00.000Z", "#
    let noLast = #""first_at": "2026-11-12T16:02:00.000Z", "last_at": null, "#
    for facts in [once, noLast] {
      let reason = try #require(DayReason.list(try notClean(seqs: [1], facts: facts)).first)
      let values = Dictionary(uniqueKeysWithValues: reason.facts.map { ($0.label, $0.value) })
      #expect(values[String(localized: L10n.dayReasonWhen)] == String(localized: L10n.dayReasonAt("11:02")))
    }
  }

  @Test("The impact is named by its kind: time without a stop, and none for a kind without one")
  func impactByKind() throws {
    let seconds = #""impact_seconds": 90, "#
    let unprotected = try #require(DayReason.list(
      try notClean(seqs: [1], kind: "unprotected_position", facts: seconds)).first)
    #expect(unprotected.facts.map(\.label) == [String(localized: L10n.dayReasonWithoutStop)])
    #expect(unprotected.facts.first?.value == Elapsed.text(seconds: 90))
    let exit = try #require(DayReason.list(try notClean(seqs: [1], kind: "safety_exit", facts: seconds)).first)
    #expect(exit.facts.isEmpty)
  }

  @Test("A day-end cause has no Times fact: its count is the trades still open")
  func dayEndHasNoTimes() throws {
    let reason = try #require(DayReason.list(
      try notClean(seqs: [1], kind: "day_end_not_clean", count: 2, facts: Self.mismatchFacts)).first)
    #expect(!reason.facts.map(\.label).contains(String(localized: L10n.dayReasonTimes)))
    #expect(reason.occurrences.count == 2)
  }

  @Test("A cause from a bot that predates the facts shows its title and hint alone")
  func noFacts() throws {
    let reason = try #require(DayReason.list(try notClean(seqs: [1])).first)
    #expect(reason.facts.isEmpty && reason.occurrences.isEmpty)
  }

  @Test("The owner's own trades are one plain line, none without them")
  func ownTrades() throws {
    let own = try notClean(seqs: [1], own: #"["SOFI", "UK"]"#)
    let list = ["SOFI", "UK"].formatted(.list(type: .and, width: .narrow))
    #expect(list == "SOFI, UK")
    #expect(DayReason.ownTrades(own) == String(localized: L10n.dayReasonOwnTrades(list)))
    #expect(DayReason.ownTrades(try notClean(seqs: [1])) == nil)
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

  /// A mismatch at 11:02 New York (ABCD, ended 11:04) and 11:41 (KLMN, no known end).
  static let mismatchFacts = #""symbols": ["ABCD", "KLMN"], "first_at": "2026-11-12T16:02:00.000Z", "#
    + #""last_at": "2026-11-12T16:41:00.000Z", "impact_seconds": 240, "occurrences": ["#
    + #"{"at": "2026-11-12T16:02:00.000Z", "ended_at": "2026-11-12T16:04:00.000Z", "symbol": "ABCD", "text": "t"}, "#
    + #"{"at": "2026-11-12T16:41:00.000Z", "ended_at": null, "symbol": "KLMN", "text": "t"}], "#

  private func notClean(
    seqs: [Int], kind: String = "reconcile_mismatch", count: Int? = nil, facts: String = "", own: String? = nil
  ) throws -> CleanDay {
    let seqText = seqs.map(String.init).joined(separator: ",")
    let countText = count.map(String.init) ?? "null"
    let ownText = own.map { #", "own_symbols": \#($0)"# } ?? ""
    let json = #"{"verdict": "not_clean", "cause": null, "causes": [{"kind": "\#(kind)", "text": "t", "count": \#(countText), "#
      + facts + #""journal_seqs": [\#(seqText)], "text_codes": []}], "reconcile_rows": 1, "first_reconcile_at": null, "#
      + #""last_reconcile_at": null, "day_end_seq": null, "cause_codes": []\#(ownText)}"#
    return try Wire.decoder().decode(CleanDay.self, from: Data(json.utf8))
  }
}
