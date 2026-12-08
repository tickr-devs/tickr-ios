import CoreGraphics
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
}
