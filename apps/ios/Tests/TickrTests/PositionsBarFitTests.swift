import SwiftUI
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

/// Close all in the title row of Positions, and on the page where the row has no room for it.
@MainActor
@Suite struct PositionsBarFitTests {
  /// Widths of the narrowest iPhone and of the usual one, in points.
  private static let narrow: CGFloat = 375
  private static let usual: CGFloat = 402
  /// About what an iPad window's buttons take in the corner, in points.
  private static let buttons: CGFloat = 80
  private static let spanish = Locale(identifier: "es_US")

  private func words(_ resource: LocalizedStringResource, _ locale: Locale) -> String {
    var resource = resource
    resource.locale = locale
    return String(localized: resource)
  }

  private func size(_ view: some View, _ text: DynamicTypeSize, _ locale: Locale, width: CGFloat) -> CGSize {
    UIHostingController(rootView: view.environment(\.dynamicTypeSize, text).environment(\.locale, locale))
      .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
  }

  /// Whether the row stands in the bar of a screen `width` wide.
  private func fits(_ text: DynamicTypeSize, _ locale: Locale, demo: Bool = false, width: CGFloat) -> Bool {
    let room = PositionsBarRoom(title: words(L10n.App.positions, locale), count: words(L10n.Positions.count(3, 20), locale),
      closeAll: words(CommandCardText.closeAllShort, locale), done: words(CommandCardText.closeAllDone, locale),
      demo: demo)
    let needs = size(room, text, locale, width: .greatestFiniteMagnitude).width
    #expect(needs > 0)
    return PositionsBarRoom.fits(needs, in: width, at: text)
  }

  @Test("The bar takes Close all only where the title stays whole beside it")
  func bar() {
    let english = Locale(identifier: "en_US")
    #expect(fits(.large, english, width: Self.narrow))
    #expect(!fits(.xxxLarge, Self.spanish, width: Self.usual))
    #expect(!fits(.xxxLarge, Self.spanish, demo: true, width: Self.usual))
    #expect(!PositionsBarRoom.fits(1, in: Self.usual, at: .accessibility1), "its stacked words are taller than a bar")
  }

  @Test("An iPad window's own buttons take their part of the bar")
  func windowButtons() {
    let needs = Self.narrow - Self.buttons / 2
    #expect(PositionsBarRoom.fits(needs, in: Self.narrow, at: .large))
    #expect(!PositionsBarRoom.fits(needs, in: Self.narrow, besides: Self.buttons, at: .large))
  }

  @Test("The small card is as wide in every state as the room asked for it", arguments: [
    DynamicTypeSize.large, .xxxLarge,
  ])
  func states(text: DynamicTypeSize) {
    for locale in [Locale(identifier: "en_US"), Self.spanish] {
      let short = Text(verbatim: words(CommandCardText.closeAllShort, locale))
      let done = Text(verbatim: words(CommandCardText.closeAllDone, locale))
      let room = size(CompactCardRoom(short, done: done), text, locale, width: .greatestFiniteMagnitude).width
      #expect(room > 0)
      for phase in ActionCard.Phase.allCases {
        let card = ActionCard(short, done: done, consequence: short, symbol: Symbols.failure, tone: .loss,
          press: .hold(seconds: Tokens.Hold.closeAllSeconds), phase: phase, compact: short) {}
        let laid = size(card.fixedSize(), text, locale, width: .greatestFiniteMagnitude).width
        #expect(abs(laid - room) < 1, "\(phase) in \(locale.identifier)")
      }
    }
  }

  @Test("On the page Close all stays inside the narrowest screen, its words wrapping", arguments: [
    DynamicTypeSize.xxxLarge, .accessibility5,
  ])
  func page(text: DynamicTypeSize) {
    let room = Self.narrow - 2 * Tokens.Space.l
    let card = PositionsCloseAll(positions: [], marks: [:], compact: false).environment(AppModel())
    let laid = size(card, text, Self.spanish, width: room)
    #expect(laid.width <= room && laid.height > 0)
  }
}
