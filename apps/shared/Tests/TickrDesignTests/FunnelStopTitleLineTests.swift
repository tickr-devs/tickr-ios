import SwiftUI
import Testing
@testable import TickrDesign
@testable import TickrKit

#if canImport(AppKit)
/// The stop line in a card's title row keeps its place when the only open position is sold.
@MainActor
@Suite struct FunnelStopTitleLineTests {
  /// Widths of a card's title row: in the first four the longer line goes under this title, in the rest both stand beside it.
  nonisolated static let widths: [CGFloat] = [340, 360, 380, 400, 420, 480, 600, 900]

  @Test("Selling the last position leaves the row as tall as it was", arguments: widths)
  func rowKeepsItsHeight(width: CGFloat) throws {
    let open = try #require(FunnelStops([.broker], bought: 8))
    let none = try #require(FunnelStops([], bought: 8))
    // Its stop is off to sell it: nothing is said of the open positions.
    let selling = try #require(FunnelStops([], bought: 8, known: false))
    let height = Self.height(open, live: true, width: width)
    #expect(Self.height(none, live: true, width: width) == height)
    #expect(Self.height(selling, live: true, width: width) == height)
  }

  @Test("Without the kept place the shorter line changes rows at some width")
  func shorterLineWouldMove() throws {
    let open = try #require(FunnelStops([.broker], bought: 8))
    let none = try #require(FunnelStops([], bought: 8))
    #expect(Self.widths.contains { Self.height(none, live: false, width: $0) < Self.height(open, live: false, width: $0) })
  }

  private static func height(_ stops: FunnelStops, live: Bool, width: CGFloat) -> CGFloat {
    let row = CardHeaderLayout(reach: Tokens.Space.m) {
      Text(verbatim: "LIVE FLOW").font(Tokens.Typography.label)
      FunnelStopTitleLine(stops, live: live) { Text(verbatim: "15:03:09 ET").font(Tokens.Typography.captionMono) }
    }
    .frame(width: width)
    .environment(\.locale, Locale(identifier: "en_US"))
    return NSHostingView(rootView: row).fittingSize.height
  }
}
#endif
