import CoreGraphics
import Testing
@testable import TickrDesign

@Suite struct GroundUnderBarTests {
  /// A bar's inset, as an iPhone's Home has it.
  private static let bar: CGFloat = 116

  private func coverage(scrolled: CGFloat) -> CGFloat {
    GroundUnderBar.coverage(offset: scrolled - Self.bar, insetTop: Self.bar)
  }

  @Test("At rest and pulled down to refresh, nothing covers the page")
  func nothingAtRest() {
    #expect(coverage(scrolled: 0) == 0)
    #expect(coverage(scrolled: -80) == 0)
  }

  @Test("The ground comes in with the scroll, never at once")
  func growsWithTheScroll() {
    #expect(coverage(scrolled: GroundUnderBar.fade / 4) == 0.25)
    #expect(coverage(scrolled: GroundUnderBar.fade / 2) == 0.5)
  }

  @Test("From the fade's length on the ground is whole")
  func wholeOnceScrolled() {
    #expect(coverage(scrolled: GroundUnderBar.fade) == 1)
    #expect(coverage(scrolled: 900) == 1)
  }
}
