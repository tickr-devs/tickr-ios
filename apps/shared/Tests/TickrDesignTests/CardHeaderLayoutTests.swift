import CoreGraphics
import Testing
@testable import TickrDesign

/// A card header's control stays beside the title unless it is wider than half the row and the
/// two do not fit whole side by side.
@MainActor
@Suite struct CardHeaderLayoutTests {
  /// A row of 300 points with 8 between title and control.
  let width: CGFloat = 300
  let spacing: CGFloat = 8

  private func under(title: CGFloat, control: CGFloat) -> Bool {
    CardHeaderLayout.controlGoesUnder(width: width, titleIdeal: title, controlIdeal: control, spacing: spacing)
  }

  @Test("A control at or under half the row stays beside, even when the title must wrap")
  func narrowControlStaysBeside() {
    #expect(!under(title: 280, control: 150))
    #expect(!under(title: 280, control: 60))
  }

  @Test("A wide control that fits whole beside a short title stays beside")
  func wideControlBesideShortTitle() {
    #expect(!under(title: 100, control: 192))
  }

  @Test("A wide control that does not fit beside the title goes under it")
  func wideControlGoesUnder() {
    #expect(under(title: 120, control: 190))
    #expect(under(title: 40, control: 300))
  }

  @Test("A control that yields goes under whenever it does not fit beside, even under half the row")
  func yieldingControl() {
    #expect(CardHeaderLayout.controlGoesUnder(
      width: width, titleIdeal: 280, controlIdeal: 120, spacing: spacing, yields: true))
    #expect(!CardHeaderLayout.controlGoesUnder(
      width: width, titleIdeal: 100, controlIdeal: 120, spacing: spacing, yields: true))
  }
}
