import CoreGraphics
import SwiftUI
import Testing
@testable import TickrDesign

@Suite struct TourScrollAimTests {
  /// A phone's visible part under its bar, the tour bar's floor and a tip.
  private let aim = TourScrollAim(visible: CGRect(x: 0, y: 100, width: 400, height: 700), floor: 700, tip: 120)
  private let pad = Tokens.Tour.spotPadding

  private func spot(_ frame: CGRect, moved shift: CGFloat) -> CGRect {
    frame.offsetBy(dx: 0, dy: shift).insetBy(dx: -pad, dy: -pad)
  }

  @Test("A card under the bar moves up until its lit area and its tip fit above the bar, centred")
  func cardUnderTheBarMovesUp() {
    let card = CGRect(x: 20, y: 600, width: 360, height: 220)
    let lit = spot(card, moved: aim.shift(target: card))
    #expect(lit.maxY + aim.tip <= 700)
    #expect(lit.minY >= 100)
    #expect(abs((lit.minY - 100) - (700 - lit.maxY - aim.tip)) < 0.001)
  }

  @Test("A card above the visible part moves down into it")
  func cardAboveMovesDown() {
    let card = CGRect(x: 20, y: -300, width: 360, height: 100)
    #expect(aim.shift(target: card) > 0)
    #expect(spot(card, moved: aim.shift(target: card)).minY >= 100)
  }

  @Test("Too tall for its tip too: the whole lit area stays above the bar")
  func tallCardKeepsAboveTheBar() {
    let card = CGRect(x: 20, y: 500, width: 360, height: 500)
    let lit = spot(card, moved: aim.shift(target: card))
    #expect(lit.maxY == 700)
    #expect(lit.minY >= 100)
  }

  @Test("Taller than the room: its top shows")
  func tallerThanTheRoomShowsItsTop() {
    let card = CGRect(x: 20, y: 400, width: 360, height: 900)
    #expect(spot(card, moved: aim.shift(target: card)).minY == 100)
  }

  @Test("No bar drawn yet: the visible part's bottom is the floor")
  func withoutBar() {
    let free = TourScrollAim(visible: aim.visible, floor: nil, tip: 0)
    let card = CGRect(x: 20, y: 900, width: 360, height: 200)
    let lit = spot(card, moved: free.shift(target: card))
    #expect(abs(lit.midY - aim.visible.midY) < 0.001)
  }

  @Test("The anchor puts the id's top where the shift takes it")
  func anchorLandsTheShift() throws {
    let id = CGRect(x: 20, y: 600, width: 360, height: 50)
    let anchor = try #require(aim.anchor(id: id, shift: -200))
    let top = aim.visible.minY + anchor.y * (aim.visible.height - id.height)
    #expect(abs(top - 400) < 0.001)
  }

  @Test("The anchor stays within the visible part, and none where the id fills it")
  func anchorBounds() throws {
    let id = CGRect(x: 20, y: 600, width: 360, height: 50)
    #expect(try #require(aim.anchor(id: id, shift: 5000)).y == 1)
    #expect(try #require(aim.anchor(id: id, shift: -5000)).y == 0)
    #expect(aim.anchor(id: CGRect(x: 0, y: 0, width: 10, height: 700), shift: 0) == nil)
  }

  @Test("A scroll stops where its content ends: the target rests short of where it fits")
  func travelClampsTheShift() {
    let travel = TourScrollTravel(down: 40, up: 300)
    #expect(travel.clamp(-200) == -200)
    #expect(travel.clamp(-500) == -300)
    #expect(travel.clamp(100) == 40)
    #expect(TourScrollTravel(down: -5, up: -5).clamp(100) == 0)
  }
}
