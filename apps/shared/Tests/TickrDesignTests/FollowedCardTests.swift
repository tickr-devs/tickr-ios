import CoreGraphics
import FactoryTesting
import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

/// When the desk takes a command's card as shown: what is in view needs no notice.
@MainActor
@Suite(.container) struct FollowedCardTests {
  @Test("A card is in view while its middle is in the visible part of the page, and always where nothing scrolls")
  func cardInView() {
    let (card, page) = (CGSize(width: 300, height: 80), CGSize(width: 300, height: 600))
    func visible(from top: CGFloat) -> CGRect { CGRect(origin: CGPoint(x: 0, y: top), size: page) }
    #expect(card.middleShows(in: nil))
    #expect(card.middleShows(in: visible(from: 0)))
    #expect(card.middleShows(in: visible(from: 39)), "its upper part scrolled away")
    #expect(!card.middleShows(in: visible(from: 41)), "above the visible part")
    #expect(card.middleShows(in: visible(from: 41 - page.height)))
    #expect(!card.middleShows(in: visible(from: 39 - page.height)), "below the visible part")
    #expect(CGSize.zero.middleShows(in: nil))
    #expect(CGSize.zero.middleShows(in: visible(from: 0)), "a card that draws nothing stands at its place")
    #expect(!CGSize.zero.middleShows(in: visible(from: 1)))
  }

  @Test("A card counts for one press at a time, and leaves none behind when it turns to another out of view")
  func cardCount() {
    let desk = CommandDesk()
    let (pause, resume) = (CommandPress.command(.entryStop(on: true)), CommandPress.command(.entryStop(on: false)))
    var card = CardCount()
    card.show(pause, on: desk)
    card.show(pause, on: desk)
    #expect(desk.shows(pause))
    card.show(resume, on: desk)
    #expect(!desk.shows(pause) && desk.shows(resume))
    card.show(nil, on: desk)
    #expect(!desk.shows(pause) && !desk.shows(resume), "scrolled out of view")
    card.show(nil, on: desk)
    card.show(pause, on: desk)
    #expect(desk.shows(pause) && !desk.shows(resume))
    card.show(nil, on: desk)
    #expect(!desk.shows(pause))
  }

  /// How tall `view` draws, in pixels; 0 when it draws nothing.
  private func height(_ view: some View) -> Int {
    ImageRenderer(content: view.frame(width: 300)).cgImage?.height ?? 0
  }

  @Test("A place whose buttons do not say why a press failed says it on its own, and only then",
    arguments: [CommandPress.start, .command(.stopBot)])
  func noteOnItsOwn(_ press: CommandPress) {
    let desk = Container.shared.commandDesk()
    #expect(height(FollowedNote(press)) == 0)
    desk.failed(press, String(localized: ButtonText.waiting))
    #expect(height(FollowedNote(press)) > 0)
  }
}
