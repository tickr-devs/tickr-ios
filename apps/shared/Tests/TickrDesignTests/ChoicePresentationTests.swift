import Testing

@testable import TickrDesign

@Suite("Choice panels: bottom sheet or popover")
struct ChoicePresentationTests {
  @Test("An upright iPhone opens a sheet; on its side, a popover beside what the panel changes")
  func iPhone() {
    #expect(ChoiceLook.opensAsSheet(narrow: true, short: false, largeText: false))
    #expect(!ChoiceLook.opensAsSheet(narrow: true, short: true, largeText: false))
    // The largest iPhone on its side has a regular width.
    #expect(!ChoiceLook.opensAsSheet(narrow: false, short: true, largeText: false))
  }

  @Test("A wide screen opens a popover")
  func wide() {
    #expect(!ChoiceLook.opensAsSheet(narrow: false, short: false, largeText: false))
  }

  @Test("A panel whose own text is of an accessibility size is a sheet on every screen", arguments: [true, false], [true, false])
  func largeText(narrow: Bool, short: Bool) {
    #expect(ChoiceLook.opensAsSheet(narrow: narrow, short: short, largeText: true))
  }
}
