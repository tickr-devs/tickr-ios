import CoreGraphics
import Testing
@testable import TickrDesign

@Suite struct SheetHeightTests {
  @Test("A sheet is its chrome plus its whole scroll content (the bot actions)")
  func chromePlusContent() {
    #expect(SheetHeight.needed(chrome: 80, content: 520) == 600)
  }

  @Test("A bar at the sheet's foot counts too, whenever it is measured")
  @MainActor func foot() {
    #expect(SheetHeight.needed(chrome: 80, content: 520, foot: 70) == 670)
    let fitting = SheetFitting()
    fitting.chrome = 0
    fitting.content = 520
    fitting.foot = 70
    #expect(fitting.needed == 590)
  }

  @Test("The chrome is the sheet's height less its scroll view's, from one pass")
  func chromeFromOnePass() {
    #expect(SheetHeight.chrome(sheet: 420, scroll: 340) == 80)
    #expect(SheetHeight.chrome(sheet: 0, scroll: 0) == nil)
  }

  @Test("Before both parts are measured, no height is asked for")
  func unmeasured() {
    #expect(SheetHeight.needed(chrome: nil, content: 520) == nil)
    #expect(SheetHeight.needed(chrome: 80, content: nil) == nil)
    #expect(SheetHeight.needed(chrome: 80, content: 0) == nil)
  }

  @Test("While the sheet moves, parts read before and after it moved ask for one height")
  @MainActor func noJumpWhileMoving() {
    // The day picker: 80 pt around a 230 pt list, first shown at half a 6.3-inch iPhone.
    let fitting = SheetFitting()
    var asked: [CGFloat] = []
    for sheet: CGFloat in [420, 310, 360, 310] {
      // The chrome comes from the new layout, the content may still be the old reading: each
      // pair has to give the same height, so the sheet never moves again.
      fitting.chrome = SheetHeight.chrome(sheet: sheet, scroll: sheet - 80)
      fitting.content = 230
      if let needed = fitting.needed { asked.append(needed) }
    }
    #expect(Set(asked) == [310])
  }
}
