#if os(macOS)
import AppKit
import SwiftUI
import Testing
import TickrDesign
import TickrKit

/// The headline's facts in a row narrower than they are, as an iPhone at the largest text size.
@MainActor
@Suite struct HeadlineBannerFitTests {
  /// A row narrower than "ENTRIES BLOCKED" on one line and wider than each of its words, in points.
  static let narrow: CGFloat = 120
  /// More height than the wrapped banner needs, in points.
  static let tall: CGFloat = 2000

  /// The width the banner takes when it is offered `narrow`.
  private func width(_ gate: EntryGate, badge: Bool) -> CGFloat {
    let start = Date(timeIntervalSince1970: 0)
    let facts = HeadlineBanner.Facts(gate: gate) { _ in SessionCountdown(kind: .closes, minutes: 70, at: start) }
    var banner = HeadlineBanner("Running", tone: .warning, arrangement: .stacked, facts: facts)
    if badge { banner = banner.badge(Badge(verbatim: "DEMO", tone: .highlight)) }
    let host = NSHostingController(rootView: banner.environment(\.dynamicTypeSize, .accessibility5))
    return host.sizeThatFits(in: CGSize(width: Self.narrow, height: Self.tall)).width
  }

  @Test("No fact runs past the row: the gate's badge wraps between its words", arguments: [true, false])
  func factsStayInTheRow(badge: Bool) {
    for gate in [EntryGate.open, .paused, .blocked, .waiting, .closed] {
      #expect(width(gate, badge: badge) <= Self.narrow, "\(gate)")
    }
  }
}
#endif
