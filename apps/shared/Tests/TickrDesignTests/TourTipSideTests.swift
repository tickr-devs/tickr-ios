import SwiftUI
import Testing
@testable import TickrDesign

@Suite struct TourTipSideTests {
  /// A layer whose tips keep between 8 pt and a floor at 900 pt.
  private let top: CGFloat = 8
  private let floor: CGFloat = 900
  private let reach = Tokens.Tour.gap + Tokens.Tour.arrowHeight

  @Test("A tip that fits below its target goes below")
  func belowWhereItFits() {
    let target = CGRect(x: 0, y: 200, width: 100, height: 40)
    #expect(TourTipPlacement.below(target, height: 200, top: top, floor: floor))
  }

  @Test("A tip that fits only above goes above")
  func aboveWhereOnlyAboveFits() {
    let target = CGRect(x: 0, y: 700, width: 100, height: 100)
    #expect(!TourTipPlacement.below(target, height: 300, top: top, floor: floor))
  }

  @Test("A tip too tall for both sides takes the side with more room, never covering the target")
  func largerSideWhenNeitherFits() {
    // A badge near the top (as the Home header's), a tip taller than the screen.
    let nearTop = CGRect(x: 0, y: 200, width: 100, height: 56)
    #expect(TourTipPlacement.below(nearTop, height: 2000, top: top, floor: floor))
    let nearFloor = CGRect(x: 0, y: 760, width: 100, height: 56)
    #expect(!TourTipPlacement.below(nearFloor, height: 2000, top: top, floor: floor))
  }

  @Test("The side's room is measured from the arrow's reach")
  func exactFitBelow() {
    let target = CGRect(x: 0, y: 200, width: 100, height: 40)
    let room = floor - target.maxY - reach
    #expect(TourTipPlacement.below(target, height: room, top: top, floor: floor))
  }

  @Test("The tip grows with the text size, no wider than the layer less its gaps")
  func widthFollowsTextSize() {
    #expect(TourTipPlacement.width(in: 1024) == Tokens.Tour.tipWidth)
    #expect(TourTipPlacement.width(in: 1024, design: Tokens.Tour.tipWidth * 3) == Tokens.Tour.tipWidth * 3)
    #expect(TourTipPlacement.width(in: 400, design: Tokens.Tour.tipWidth * 3) == 400 - Tokens.Tour.gap * 2)
  }

  /// A layer of an iPhone on its side, and the gear standing over its trailing edge.
  private let space = CGRect(x: 62, y: 0, width: 750, height: 382)
  private let margins = EdgeInsets(top: 0, leading: 62, bottom: 20, trailing: 62)
  private let gear = CGRect(x: 790, y: 4, width: 44, height: 44)

  @MainActor @Test("A target in the screen's side margin is on screen, and its tip stands under it")
  func targetInTheSideMargin() throws {
    #expect(TourLayer.spot(gear.offsetBy(dx: 6, dy: 0), in: space) == nil)
    let local = try #require(TourLayer.spot(gear.offsetBy(dx: 6, dy: 0), in: space, margins: margins))
    let width: CGFloat = 270
    let x = TourTipPlacement.leading(local, width: width, room: space.width, margins: margins)
    #expect(x < local.minX && x + width == local.maxX)
  }

  @Test("Any other tip keeps a gap off the layer's sides")
  func gapOffTheSides() {
    let width: CGFloat = 270
    let end = CGRect(x: 700, y: 4, width: 40, height: 40)
    #expect(TourTipPlacement.leading(end, width: width, room: 750, margins: margins) == 750 - Tokens.Tour.gap - width)
    let start = CGRect(x: 10, y: 4, width: 40, height: 40)
    #expect(TourTipPlacement.leading(start, width: width, room: 750, margins: margins) == Tokens.Tour.gap)
  }
}
