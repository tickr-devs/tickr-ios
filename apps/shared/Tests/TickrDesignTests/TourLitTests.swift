import CoreGraphics
import Testing
@testable import TickrDesign
import TickrKit

/// What the tour's ring lights from one tip to the next (`TourLayer.lit`).
@Suite struct TourLitTests {
  private let spot = CGRect(x: 20, y: 400, width: 360, height: 120)
  private let held = CGRect(x: 20, y: 100, width: 360, height: 200)

  @Test("Once settled the ring is on the target")
  func settledLightsTheTarget() {
    #expect(TourLayer.lit(spot: spot, held: held, settling: false, drawn: .chart) == spot)
  }

  @Test("A layer that drew the last tip keeps its lit area while the new one settles, Back too")
  func drawnLayerHolds() {
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .chart) == held)
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .today) == held)
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .alerts) == held)
    // The same tip shown again (Show the Tour on its first tip) keeps its lit area too.
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: .paper) == held)
  }

  @Test("A layer that has drawn no tip yet lights nothing until its target settles")
  func newLayerWaits() {
    #expect(TourLayer.lit(spot: spot, held: held, settling: true, drawn: nil) == nil)
  }
}
