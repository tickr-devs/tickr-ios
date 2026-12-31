import Testing
@testable import TickrDesign

@Suite struct FittedRowsTests {
  @Test("A fitted list is built whole up to its limit")
  func fittedRowsLimit() {
    #expect(FittedRowsLimit.buildsWhole(FittedRowsLimit.whole))
    #expect(!FittedRowsLimit.buildsWhole(FittedRowsLimit.whole + 1))
  }
}
