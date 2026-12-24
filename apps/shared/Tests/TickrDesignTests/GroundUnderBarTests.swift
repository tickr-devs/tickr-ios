import Testing
@testable import TickrDesign

@Suite("The ground behind a bar without a background")
struct GroundUnderBarTests {
  @Test("At rest and pulled down the first line is not covered; scrolled, the ground stands behind the bar", arguments: [
    (-116.0, false), (-180.0, false), (-115.0, false), (-90.0, true), (400.0, true),
  ])
  func shows(offset: Double, shown: Bool) {
    #expect(GroundUnderBar.scrolled(offset: offset, insetTop: 116) == shown)
  }
}
