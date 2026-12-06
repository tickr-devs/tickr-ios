import Foundation
import Testing
@testable import TickrKit

@Suite("Causes the API writes itself, in the person's language")
struct ProseTextTests {
  func days() throws -> [DaySummary] {
    try Wire.decoder().decode(DaysV1.self, from: fixture("days-v1.json")).days
  }

  @Test("Each part reads as its sentence; a quoted fence reads as its title and its own cause")
  func cleanDayCauses() throws {
    let days = try days()
    let open = try #require(days.first { $0.clean.cause == "the day is not over" })
    #expect(ApiText.prose(open.clean.causeCodes, text: open.clean.cause)
      == ProseReason.dayNotOver.text([:]))

    let dirty = try #require(days.first { $0.clean.verdict == .notClean })
    let mismatch = try #require(dirty.clean.causes.first { $0.kind == .reconcileMismatch })
    let part = try #require(mismatch.textCodes.first)
    let fence = try #require(FenceReason.quantityMismatch.text(part.params))
    #expect(ApiText.prose(mismatch.textCodes, text: mismatch.text)
      == ApiText.fenceTitle("quantity-mismatch:t-0006") + ApiText.detailSeparator + fence)
    #expect(ApiText.prose(mismatch.textCodes, text: mismatch.text) != mismatch.text)

    // Two known parts read as their sentences joined by the prose separator.
    let detail = ["detail": "foreign-order:manual-1: open order not in our records"]
    let reconcile = ReasonV1(code: ProseReason.reconcileMismatch.rawValue, params: detail)
    let reconcileText = try #require(ProseReason.reconcileMismatch.text(detail))
    #expect(ApiText.prose([part, reconcile], text: "bot words")
      == ApiText.fenceTitle("quantity-mismatch:t-0006") + ApiText.detailSeparator + fence
      + ApiText.proseSeparator + reconcileText)
  }

  @Test("No codes, an unknown code or a missing value: the bot's own words, never half translated")
  func fallback() {
    let known = ReasonV1(code: ProseReason.dayNotOver.rawValue, params: [:])
    let unknown = ReasonV1(code: "unrecognized", params: [:])
    let missing = ReasonV1(code: ProseReason.safetyExit.rawValue, params: [:])
    #expect(ApiText.prose([], text: "bot words") == "bot words")
    #expect(ApiText.prose([known, unknown], text: "bot words") == "bot words")
    #expect(ApiText.prose([missing], text: "bot words") == "bot words")
    #expect(ApiText.prose([known], text: nil) == nil)
  }
}
