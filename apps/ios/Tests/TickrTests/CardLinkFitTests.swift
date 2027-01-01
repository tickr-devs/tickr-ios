import SwiftUI
import Testing
import TickrDesign
import TickrKit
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
}
