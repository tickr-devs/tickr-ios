import AppKit
import SwiftUI
import Testing
@testable import TickrScreens

@Suite("Risk: the position tiles' columns")
struct SlotGridTests {
  /// Least tile and the gap between two, in points.
  static let least: CGFloat = 100
  static let gap: CGFloat = 8

  private func columns(_ width: CGFloat) -> Int {
    SlotGrid.columns(width: width, most: 3, least: Self.least, spacing: Self.gap)
  }

  @Test("Three across a wide card, however wide")
  func wide() {
    #expect(columns(316) == 3)
    #expect(columns(2_000) == 3)
    #expect(columns(.infinity) == 3)
  }

  @Test("Fewer when a tile would be narrower than its stop and price, never none")
  func narrow() {
    #expect(columns(315) == 2)
    #expect(columns(208) == 2)
    #expect(columns(207) == 1)
    #expect(columns(0) == 1)
  }

  @Test("A tile whose stop line needs more than the least width takes it, in one column less")
  @MainActor func longStop() {
    /// Height of a tile, in points.
    let tile: CGFloat = 40
    func height(line: CGFloat) -> CGFloat {
      let grid = SlotGrid(most: 3, least: Self.least, spacing: Self.gap) {
        ForEach(0..<3, id: \.self) { _ in
          Color.clear.frame(width: line, height: tile).frame(maxWidth: .infinity)
        }
      }
      return NSHostingView(rootView: grid.frame(width: 316)).fittingSize.height
    }
    #expect(height(line: Self.least) == tile)
    #expect(height(line: Self.least + 1) == 2 * tile + Self.gap)
  }
}
