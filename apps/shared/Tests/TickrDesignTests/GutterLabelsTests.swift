import CoreGraphics
import Testing
@testable import TickrDesign

@Suite struct GutterLabelsTests {
  typealias Label = GutterLabels.Label

  @Test("Labels far apart stay at their levels")
  func apartStay() {
    let ys = GutterLabels.place([Label(y: 20, rank: 0), Label(y: 90, rank: 1), Label(y: 150, rank: 2)],
      spacing: 18, height: 170)
    #expect(ys == [20, 90, 150])
  }

  @Test("Now on the entry goes above it, both moved apart around their level")
  func nowAboveEntry() {
    // Now just below the entry: it still goes above.
    let ys = GutterLabels.place([Label(y: 82, rank: 0), Label(y: 80, rank: 1)], spacing: 18, height: 170)
    #expect(ys[0] < ys[1])
    #expect(ys[1] - ys[0] >= 18)
    #expect(abs((ys[0] + ys[1]) / 2 - 81) < 0.001)
  }

  @Test("Labels stay inside the column and apart at its edges")
  func insideColumn() {
    let ys = GutterLabels.place([Label(y: 168, rank: 0), Label(y: 170, rank: 1), Label(y: 169, rank: 2)],
      spacing: 18, height: 170)
    #expect(ys.allSatisfy { $0 >= 0 && $0 <= 170 })
    let sorted = ys.sorted()
    #expect(sorted[1] - sorted[0] >= 18 && sorted[2] - sorted[1] >= 18)
    #expect(ys[0] < ys[1] && ys[1] < ys[2])
    let top = GutterLabels.place([Label(y: 0, rank: 1), Label(y: 2, rank: 0)], spacing: 18, height: 170)
    #expect(top[1] == 0 && top[0] == 18)
  }
}
