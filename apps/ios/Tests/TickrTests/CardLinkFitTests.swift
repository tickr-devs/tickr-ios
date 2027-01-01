import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens
import UIKit

/// A link in a card's last line takes its drawn height in the layout: its touch target reaches past it
/// and adds nothing to the card's padding.
@MainActor
@Suite struct CardLinkFitTests {
  @Test("A link that ends a card is laid out as tall as its capsule")
  func drawnHeight() {
    let link = HeaderLink(RiskRoomText.limits, endsCard: true) {}.environment(\.dynamicTypeSize, .large)
    let host = UIHostingController(rootView: link)
    host.view.layoutIfNeeded()
    let size = host.sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
    #expect(size.height == Tokens.Size.headerLink)
  }

  @Test("The symbol card that loads is as tall as the symbol's own, so the table over it keeps its height")
  func loadingDetail() throws {
    let mover = try #require(try fixture(MoversV1.self, "movers-v1.json").movers.first)
    let row = try #require(try fixture(SymbolsV1.self, "symbols-v1.json").rows.first)
    let line = SymbolsLine(symbol: row.symbol, row: row, mover: mover, positions: nil)
    // As the detail stands under the table of an upright iPad.
    let width: CGFloat = 640
    let panel = SymbolsDetailPanel(line: line).environment(AppModel(baseURL: APIClient.defaultBaseURL))
    #expect(abs(height(panel, width: width) - height(SymbolsSkeletonDetail(), width: width)) <= 1)
  }

  private func height(_ view: some View, width: CGFloat) -> CGFloat {
    let host = UIHostingController(rootView: view.environment(\.dynamicTypeSize, .large))
    host.view.layoutIfNeeded()
    return host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
  }
}
