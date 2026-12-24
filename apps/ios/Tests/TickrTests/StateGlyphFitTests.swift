import SwiftUI
import Testing
@testable import Tickr
@testable import TickrDesign
import TickrKit
import UIKit

/// A state's symbol grows with the text: on a tile that does not, it covers the tile and touches the
/// ticker beside it.
@MainActor
@Suite struct StateGlyphFitTests {
  private func size(_ view: some View, text: DynamicTypeSize) -> CGSize {
    UIHostingController(rootView: view.environment(\.dynamicTypeSize, text))
      .sizeThatFits(in: CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
  }

  @Test("The symbol stays on its tile", arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility5])
  func onTile(text: DynamicTypeSize) {
    let symbol = "checkmark.shield"
    let label = Text(verbatim: symbol)
    let tiles: [(StateGlyph.Style, Font)] = [
      (.compact, Tokens.Typography.caption.weight(.semibold)), (.tile, Tokens.Typography.symbol),
      (.round, Tokens.Typography.symbol),
    ]
    for (style, font) in tiles {
      let tile = size(StateGlyph(symbol, tone: .neutral, label: label, style: style), text: text)
      let drawn = size(Image(systemName: symbol).font(font), text: text)
      #expect(drawn.width < tile.width && drawn.height < tile.height, "\(style)")
    }
  }

  @Test("An icon button's symbol stays in its circle", arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility5])
  func inCircle(text: DynamicTypeSize) {
    let symbol = "arrow.clockwise"
    for (compact, font) in [(false, Tokens.Typography.symbol), (true, Tokens.Typography.symbolCompact)] {
      // The circle itself: around the button stands its touch target, which is larger.
      let circle = size(Image(systemName: symbol).modifier(IconCircle(compact: compact)), text: text)
      let drawn = size(Image(systemName: symbol).font(font), text: text)
      #expect(drawn.width < circle.width && drawn.height < circle.height, "compact \(compact)")
    }
  }

  @Test("A trade mark's arrow stays in its circle", arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility5])
  func inMarker(text: DynamicTypeSize) {
    let side = CandleChart.markerSide
    for symbol in ["arrowtriangle.up.fill", "arrowtriangle.down.fill"] {
      let face = TradeMarkerFace(image: Image(systemName: symbol), colour: .clear)
      let drawn = size(face.arrow, text: text)
      #expect(size(face, text: text) == CGSize(width: side, height: side), "\(symbol)")
      #expect(drawn.width < side && drawn.height < side, "\(symbol)")
    }
  }
}
