import AppKit
import SwiftUI
import Synchronization
import Testing
@testable import TickrScreens

@Suite("Card grid")
struct CardGridTests {
  /// Every card 100 points tall at any width.
  private static func fixedHeight(_: Int, _: ProposedViewSize) -> CGFloat { 100 }

  private let grid = CardGrid(
    arrangements: [
      CardArrangement(minWidth: 600, rows: [
        CardRow(columns: [
          CardColumn(width: .fixed(200), cards: [0, 1]),
          CardColumn(width: .share(1), cards: [2]),
        ])
      ]),
      CardArrangement(minWidth: 0, rows: [
        CardRow(columns: [CardColumn(width: .share(1), cards: [2, 0, 1])])
      ]),
    ],
    spacing: 10)

  @Test("The widest arrangement the width allows is used, the last one below every threshold")
  func picksByWidth() {
    #expect(grid.arrangement(for: 800)?.minWidth == 600)
    #expect(grid.arrangement(for: 600)?.minWidth == 600)
    #expect(grid.arrangement(for: 599)?.minWidth == 0)
  }

  @Test("Columns share what fixed columns and gaps leave; every card keeps its own height")
  func wideLayout() {
    let plan = grid.plan(width: 810, count: 3, height: Self.fixedHeight)
    #expect(plan.frames[0] == CGRect(x: 0, y: 0, width: 200, height: 100))
    #expect(plan.frames[1] == CGRect(x: 0, y: 110, width: 200, height: 100))
    // The shorter column's card is not stretched to the taller column's height.
    #expect(plan.frames[2] == CGRect(x: 210, y: 0, width: 600, height: 100))
    #expect(plan.size == CGSize(width: 810, height: 210))
  }

  @Test("A narrow width stacks the same cards in the narrow arrangement's order, each at its own height")
  func narrowLayout() {
    let plan = grid.plan(width: 400, count: 3, height: Self.fixedHeight)
    #expect(plan.frames[2] == CGRect(x: 0, y: 0, width: 400, height: 100))
    #expect(plan.frames[0] == CGRect(x: 0, y: 110, width: 400, height: 100))
    #expect(plan.frames[1] == CGRect(x: 0, y: 220, width: 400, height: 100))
    #expect(plan.size == CGSize(width: 400, height: 320))
  }

  /// A card that notes the heights it is offered as it is placed.
  private struct Probe: Layout {
    final class Offers: Sendable { let heights = Mutex<[CGFloat?]>([]) }
    let offers: Offers

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
      CGSize(width: proposal.width ?? 0, height: 100)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
      offers.heights.withLock { $0.append(proposal.height) }
      subviews.first?.place(at: bounds.origin, proposal: proposal)
    }
  }

  @Test("A placed card is asked for its own height, never offered the measured one to fit into")
  @MainActor func placedAtOwnHeight() {
    let offers = Probe.Offers()
    let card = CardArrangement(minWidth: 0, rows: [CardRow(columns: [CardColumn(width: .share(1), cards: [0])])])
    let view = NSHostingView(rootView: CardGrid(arrangements: [card], spacing: 10) {
      Probe(offers: offers) { Color.clear }
    })
    view.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
    view.layoutSubtreeIfNeeded()
    let heights = offers.heights.withLock { $0 }
    #expect(!heights.isEmpty)
    #expect(heights.allSatisfy { $0 == nil })
  }
}
