import CoreGraphics
import Testing
@testable import Tickr

/// The rule that keeps the demo day switch under the finger: only the list's own layout is
/// corrected, any other scroll ends the hold.
@Suite struct RowPlaceTests {
  /// A list 800 points tall under a bar of 100, over a tab strip of 34.
  static let page = RowHold.Page(height: 800, top: 100, bottom: 34)

  /// The switch 1000 points down a content of 3000, the page scrolled to 600.
  private func hold() -> RowHold { RowHold(row: 1000, content: 3000, offset: 600) }

  @Test("Cards gone above the row scroll the page by as much")
  func cardsGo() {
    var hold = hold()
    #expect(hold.step(row: 700, content: 2700, offset: 600, page: Self.page) == .put(offset: 300, room: 0))
    // The correction itself calls back: nothing is left to do.
    #expect(hold.step(row: 700, content: 2700, offset: 300, page: Self.page) == .rest)
  }

  @Test("Cards that come later are answered from the first place, not from the last")
  func cardsComeBack() {
    var hold = hold()
    _ = hold.step(row: 700, content: 2700, offset: 600, page: Self.page)
    #expect(hold.step(row: 900, content: 2900, offset: 300, page: Self.page) == .put(offset: 500, room: 0))
  }

  @Test("A content too short for the row's place gets room under it, given back once it is long enough")
  func shortContent() {
    var hold = hold()
    #expect(hold.step(row: 900, content: 1100, offset: 600, page: Self.page) == .put(offset: 500, room: 166))
    #expect(hold.step(row: 900, content: 2900, offset: 500, page: Self.page) == .put(offset: 500, room: 0))
  }

  @Test("The page never scrolls above its own top")
  func top() {
    var hold = hold()
    #expect(hold.step(row: 200, content: 3000, offset: 600, page: Self.page) == .put(offset: -100, room: 0))
  }

  @Test("A scroll the layout did not cause ends the hold: a tap on the status bar, VoiceOver")
  func otherScroll() {
    var hold = hold()
    #expect(hold.step(row: 1000, content: 3000, offset: -100, page: Self.page) == .end)
  }

  @Test("A layout that moves nothing leaves the page alone")
  func rest() {
    var hold = hold()
    #expect(hold.step(row: 1000.4, content: 3000.2, offset: 600, page: Self.page) == .rest)
  }
}
