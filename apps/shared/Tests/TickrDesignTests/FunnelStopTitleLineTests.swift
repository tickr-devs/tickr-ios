import SwiftUI
import Testing
@testable import TickrDesign
@testable import TickrKit

#if canImport(AppKit)
/// The stop line in a card's title row keeps its place through the stop's changes and the sale of the only
/// position, with the same number bought.
@MainActor
@Suite struct FunnelStopTitleLineTests {
  /// Widths of a card's title row, in points: from one where the longest line wraps under the title to
  /// one where every line stands beside it.
  nonisolated static let widths: [CGFloat] = [240, 280, 300, 320, 340, 360, 380, 400, 420, 440, 480, 520, 600, 900]

  /// The day's line with no position, with one whose stop is of each kind, and while it is sold (its
  /// stop is off: nothing is said of the open positions).
  private static func lines() throws -> [FunnelStops] {
    let none = try #require(FunnelStops([], bought: 8))
    let selling = try #require(FunnelStops([], bought: 8, known: false))
    return [none, selling] + none.withOneOpen
  }

  @Test("The only position's stop changes and its sale leave the row as tall as it was", arguments: widths)
  func rowKeepsItsHeight(width: CGFloat) throws {
    let heights = try Self.lines().map { Self.height($0, live: true, width: width) }
    #expect(Set(heights).count == 1, "\(heights)")
  }

  @Test("Without a current status only the time shows, in a row as tall as it was", arguments: widths)
  func rowKeepsItsHeightWithoutAStatus(width: CGFloat) throws {
    for stops in try Self.lines() {
      #expect(Self.height(stops, live: true, current: false, width: width) == Self.height(stops, live: true, width: width))
    }
  }

  @Test("Without the kept place the lines differ in height, wrapped under the title and beside it",
    arguments: [CGFloat(300), 360])
  func linesWouldMove(width: CGFloat) throws {
    let heights = try Self.lines().map { Self.height($0, live: false, width: width) }
    #expect(Set(heights).count > 1, "\(heights)")
  }

  private static func height(_ stops: FunnelStops, live: Bool, current: Bool = true, width: CGFloat) -> CGFloat {
    let row = CardHeaderLayout(reach: Tokens.Space.m) {
      Text(verbatim: "LIVE FLOW").font(Tokens.Typography.label)
      FunnelStopTitleLine(stops, live: live, current: current) {
        Text(verbatim: "15:03:09 ET").font(Tokens.Typography.captionMono)
      }
    }
    .frame(width: width)
    .environment(\.locale, Locale(identifier: "en_US"))
    return NSHostingView(rootView: row).fittingSize.height
  }
}
#endif
