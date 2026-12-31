import AppKit
import Foundation
import SwiftUI
import Testing
import TickrDesign
@testable import TickrKit
@testable import TickrScreens

@Suite("The stages of the Overview pipeline")
struct FlowStagesTests {
  /// The latest reconciliation of the full flow fixture (match) and of the empty one (unknown).
  private func latest(_ name: String) throws -> FlowReconcileV1 {
    try fixture(FlowV1.self, name).reconcile
  }

  @Test("While the day's flow is awaited a stage shows its count or a dash, never the status's words")
  func wordsWaitForTheFlow() {
    #expect(FlowStages.value(count: nil, words: "words", awaited: true) == nil)
    #expect(FlowStages.value(count: nil, words: "words", awaited: false) == "words")
    #expect(FlowStages.value(count: "20", words: "words", awaited: true) == "20")
    #expect(FlowStages.value(count: "20", words: "words", awaited: false) == "20")
  }

  @Test("A missing value says its cause, or that the flow is loading, never that the bot does not report it")
  func missingValueWhileAwaited() {
    #expect(FlowStages.note(nil, awaited: true) == String(localized: L10n.Common.loading))
    #expect(FlowStages.note("cause", awaited: true) == "cause")
    #expect(FlowStages.note("cause", awaited: false) == "cause")
    #expect(FlowStages.note(nil, awaited: false) == nil)
  }

  /// The height `row` takes in a card `width` points wide.
  @MainActor private func height(_ row: some View, width: CGFloat = 800) -> CGFloat {
    let view = NSHostingView(rootView: row.frame(width: width))
    view.frame = CGRect(origin: .zero, size: view.fittingSize)
    view.layoutSubtreeIfNeeded()
    return view.fittingSize.height
  }

  @Test("The chips' outline is as tall as the chips, those of skipped symbols too", arguments: [true, false])
  @MainActor func outlineIsAsTallAsTheChips(skipped: Bool) throws {
    let chips = try fixture(FlowV1.self, "flow-v1.json").chips.filter { ($0.excludedCause != nil) == skipped }
    try #require(!chips.isEmpty)
    let row = FlowChips(chips: chips, moving: false).environment(AppModel(baseURL: APIClient.defaultBaseURL))
    let outline = height(FlowChipsOutline())
    #expect(outline > 0)
    #expect(height(row) == outline)
  }

  @Test("Live fences outrank a matching reconciliation")
  func fencesBeforeMatch() throws {
    let fences = try #require(try latest("flow-v1.json").fences)
    let stage = FlowStages.reconcile(liveFences: fences, latest: try latest("flow-v1.json"), current: true)
    #expect(stage.value == String(localized: L10n.Common.fences(fences.count)))
    #expect(stage.value != String(localized: L10n.Flow.match))
    #expect(stage.agrees == false)
  }

  @Test("The fences of a pause or an ordinary close are amber; any other fence and a mismatch are red")
  func calmFences() throws {
    let latest = try latest("flow-v1.json")
    let fences = try #require(latest.fences)
    #expect(FlowStages.reconcile(liveFences: fences, calm: true, latest: latest, current: true).tone == .warning)
    #expect(FlowStages.reconcile(liveFences: fences, latest: latest, current: true).tone == .loss)
  }

  @Test("A match is amber once the status no longer stands")
  func oldMatch() throws {
    let match = try latest("flow-v1.json")
    let old = FlowStages.reconcile(liveFences: [], latest: match, current: false)
    #expect(old.value == String(localized: L10n.Flow.match))
    #expect(old.tone == .warning)
    #expect(FlowStages.reconcile(liveFences: [], latest: match, current: true).tone == nil)
  }

  @Test("Risk is red for a stopped bot, however old its status, and grey while nothing is known of now")
  func riskOfTheLastAnswer() throws {
    let answer = { (name: String) in try fixture(StatusResponseV1.self, "status-response-v1.\(name).json") }
    let tone = { (response: StatusResponseV1?, failed: Bool) in Tone.risk(response, readFailed: failed, run: nil) }
    let stopped = try answer("operator-stopped")
    #expect(stopped.stale && tone(stopped, false) == .loss && tone(stopped, true) == .loss)
    let current = try fixture(StatusResponseV1.self, "status-response-v1.json")
    #expect(tone(current, false) == current.status?.riskTone)
    #expect(tone(current, true) == .neutral)
    #expect(try tone(answer("stale"), false) == .neutral)
    #expect(try tone(answer("unavailable"), false) == .neutral)
    #expect(tone(nil, false) == .neutral)
  }

  @Test("Risk is grey while a bot that holds nothing is off by its schedule")
  func riskOffBySchedule() throws {
    let data = try Data(contentsOf: fixturesDir.appendingPathComponent("status-response-v1.off-schedule.json"))
    var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(object["status"] as? [String: Any])
    status["positions"] = [Any]()
    status["position"] = NSNull()
    status["working_entries"] = [Any]()
    // Written at the end of the last session: a stop before a missed run counts as silence.
    status["written_at"] = "2026-11-21T01:00:00.123Z"
    object["status"] = status
    let off = try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: object))
    let run = try #require(BotRun.make(response: off, staleSeconds: nil, now: off.servedAt.date))
    #expect(run.calm)
    #expect(Tone.risk(off, readFailed: false, run: run) == .neutral)
    #expect(Tone.risk(off, readFailed: false, run: nil) == .loss, "without a run at rest it is an alarm")
  }

  @Test("Without live fences a match reads as a match")
  func match() throws {
    let stage = FlowStages.reconcile(liveFences: [], latest: try latest("flow-v1.json"), current: true)
    #expect(stage == .init(value: String(localized: L10n.Flow.match), note: nil, check: .agrees))
    #expect(stage.tone == nil)
  }

  @Test("An unknown agreement is not shown as fine; its cause becomes the tooltip")
  func unknown() throws {
    let empty = try latest("flow-v1.empty.json")
    let stage = FlowStages.reconcile(liveFences: [], latest: empty, current: true)
    #expect(stage.value == nil)
    #expect(stage.note == empty.agreementCauseText)
    #expect(stage.note != empty.agreementCause)
    #expect(stage.agrees == nil)
    #expect(FlowStages.reconcile(liveFences: nil, latest: nil, current: true) == .init(value: nil, note: nil, check: .unknown))
  }

  /// A recorded day's clean-day verdict, with `causes` as JSON.
  private func clean(_ verdict: String, rows: Int, causes: String = "[]") throws -> CleanDay {
    let json = """
      {"verdict": "\(verdict)", "cause": null, "causes": \(causes), "reconcile_rows": \(rows),
       "first_reconcile_at": null, "last_reconcile_at": null, "day_end_seq": 1}
      """
    return try Wire.decoder().decode(CleanDay.self, from: Data(json.utf8))
  }

  @Test("A recorded clean day with reconciliation passes reads as a match, not a bare dash")
  func recordedMatch() throws {
    let stage = FlowStages.reconcile(recorded: try clean("clean", rows: 3))
    #expect(stage == .init(value: String(localized: L10n.Flow.match), note: nil, check: .agrees))
  }

  @Test("A recorded mismatch reads as a mismatch; a day with no pass or no verdict stays unknown")
  func recordedOther() throws {
    let mismatch = """
      [{"kind": "reconcile_mismatch", "text": "positions differ", "journal_seqs": [7]}]
      """
    #expect(FlowStages.reconcile(recorded: try clean("not_clean", rows: 3, causes: mismatch)).agrees == false)
    #expect(FlowStages.reconcile(recorded: try clean("clean", rows: 0)).value == nil)
    #expect(FlowStages.reconcile(recorded: try clean("unknown", rows: 3)).agrees == nil)
  }
}
