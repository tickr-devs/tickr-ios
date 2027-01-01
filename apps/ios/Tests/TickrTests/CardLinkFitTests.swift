import SwiftUI
import Testing
import TickrDesign
import TickrKit
import UIKit

/// A card's link takes its drawn height in the layout: its touch target reaches past it and adds
/// nothing to the card's padding over a title or under the card's last line.
@MainActor
@Suite struct CardLinkFitTests {
  @Test("A card's link is laid out as tall as its capsule")
  func drawnHeight() {
    let link = HeaderLink(RiskRoomText.limits) {}.environment(\.dynamicTypeSize, .large)
    let host = UIHostingController(rootView: link)
    host.view.layoutIfNeeded()
    let size = host.sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
    #expect(size.height == Tokens.Size.headerLink)
  }
}
