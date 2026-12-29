import AppKit
import SwiftUI
import Testing
import TickrDesign
@testable import TickrScreens

/// The open position's card in the Chart's rail.
@MainActor
@Suite struct PositionCardHeadTests {
  @Test("A long result stays on one line in the rail: R never goes under its number")
  func aLongResultKeepsItsLine() {
    let room = ChartRail.width - Tokens.Space.m * 2
    let head = height(PositionCardHead(r: Decimal(string: "340.8")).frame(width: room))
    let broken = height(Text(verbatim: "+340.8\nR").font(Tokens.Typography.figure))
    #expect(head < broken)
  }

  private func height(_ view: some View) -> CGFloat {
    NSHostingView(rootView: view).fittingSize.height
  }
}
