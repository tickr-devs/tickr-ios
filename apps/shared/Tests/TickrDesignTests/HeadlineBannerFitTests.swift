#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

/// The headline's facts in a row narrower than one of them, as an iPhone at the largest text size. The
/// row reports the width it is offered even when a fact is drawn past it, so the tests look at the
/// height: a fact that wraps makes the banner taller, one that runs past the edge does not.
@MainActor
@Suite struct HeadlineBannerFitTests {
  /// The row's width as a share of the fact's own on one line: too narrow for the line, wide enough for
  /// each of its words.
  static let narrow: CGFloat = 0.75
  /// More room than any banner needs, in points.
  static let ample: CGFloat = 2000
  /// What rounding heights to the screen's pixels may add, in points.
  static let rounding: CGFloat = 1

  private func size(_ view: some View, width: CGFloat = ample) -> CGSize {
    NSHostingController(rootView: view.environment(\.dynamicTypeSize, .accessibility5))
      .sizeThatFits(in: CGSize(width: width, height: Self.ample))
  }

  /// The height the facts take in a banner `width` wide, without the gap over them.
  private func factsHeight(gate: EntryGate?, countdown: SessionCountdown?, width: CGFloat) -> CGFloat {
    func height(_ facts: HeadlineBanner.Facts?) -> CGFloat {
      let banner = HeadlineBanner("Running", tone: .warning, arrangement: .stacked, facts: facts)
        .badge(Badge(verbatim: "DEMO", tone: .highlight))
      return size(banner, width: width).height
    }
    return height(HeadlineBanner.Facts(gate: gate) { _ in countdown }) - height(nil) - Tokens.Headline.lineGap
  }

  @Test("The gate's badge wraps between its words", arguments: [EntryGate.paused, .blocked])
  func gateBadge(gate: EntryGate) {
    let badge = Badge(gate.title, symbol: gate.symbol, tone: gate.tone)
    let line = size(badge)
    let row = line.width * Self.narrow
    let wrapped = size(badge, width: row).height
    #expect(wrapped > line.height + Self.rounding)
    #expect(abs(factsHeight(gate: gate, countdown: nil, width: row) - wrapped) <= Self.rounding)
  }

  @Test("The countdown's label wraps between its words, over the time left")
  func countdownLabel() {
    let countdown = SessionCountdown(kind: .closes, minutes: 70, at: Date(timeIntervalSince1970: 0))
    let label = size(HStack(spacing: Tokens.Headline.countdownGap) {
      Image(systemName: HeadlineBanner.clockSymbol)
      Text(verbatim: countdown.label)
    }.font(Tokens.Headline.countdown))
    let value = size(Text(verbatim: countdown.value()).font(Tokens.Headline.countdownValue))
    let oneLineEach = label.height + Tokens.Headline.countdownGap + value.height
    #expect(factsHeight(gate: nil, countdown: countdown, width: label.width * Self.narrow) > oneLineEach + Self.rounding)
  }
}
#endif
