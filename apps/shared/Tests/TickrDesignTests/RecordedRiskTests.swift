import Foundation
import Testing
@testable import TickrDesign

@Suite("The risk of a recorded day")
@MainActor
struct RecordedRiskTests {
  @Test("The bar is the share of that day's limit its loss took, never past the limit")
  func shareOfTheLimit() {
    #expect(RecordedRiskPanel.lost(120, of: 5000) == 0)
    #expect(RecordedRiskPanel.lost(0, of: 5000) == 0)
    #expect(RecordedRiskPanel.lost(-2500, of: 5000) == 0.5)
    #expect(RecordedRiskPanel.lost(-6000, of: 5000) == 1)
    #expect(RecordedRiskPanel.lost(-100, of: 0) == 0)
  }
}
