import SwiftUI
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// The tile at the head of a settings row grows with its symbol, so the symbol never reaches the words
/// beside it or the card's edge.
@MainActor
@Suite struct SettingsTileTests {
  /// Room to measure in, wider than any tile, in points.
  static let room = CGSize(width: 300, height: 300)

  private func size(_ view: some View, text: DynamicTypeSize) -> CGSize {
    UIHostingController(rootView: view.environment(\.dynamicTypeSize, text)).sizeThatFits(in: Self.room)
  }

  @Test("A device's symbol stays inside its tile at every text size", arguments: DynamicTypeSize.allCases)
  func symbolInside(text: DynamicTypeSize) {
    for family in [DeviceCard.Family.iPhone, .iPad, .mac, .web, .unknown] {
      let symbol = DevicesList.symbol(family)
      let drawn = size(Image(systemName: symbol).font(Tokens.Typography.body)
        .dynamicTypeSize(...SymbolTile<Color, Color>.largestText), text: text)
      let tile = size(SettingsTile(systemImage: symbol), text: text)
      #expect(drawn.width <= tile.width)
      #expect(drawn.height <= tile.height)
    }
  }
}
