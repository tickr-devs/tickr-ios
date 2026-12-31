import CoreGraphics
import Testing
import TickrDesign
@testable import TickrScreens

@Suite("The Mac chart's panes share the card's height (mockup v103)")
struct PaneStackTests {
  @Test("Study panes are fixed; the price pane fills the rest, never below its least")
  func priceFillsTheRest() {
    let pane = Tokens.Chart.studyPaneHeight
    let axis = Tokens.Chart.timeAxisHeight
    // A tall page, an upright iPad's: the price pane grows to its foot.
    #expect(PaneStack.height(available: 1_100, studies: 2) == 1_100)
    #expect(PaneStack.priceHeight(available: 1_100, studies: 2) == 1_100 - 2 * pane - axis)
    // It takes exactly what the panes and the time axis leave.
    #expect(PaneStack.priceHeight(available: 400 + 2 * pane + axis, studies: 2) == 400)
    // Short: never below its least.
    #expect(PaneStack.priceHeight(available: 200, studies: 5) == Tokens.Chart.priceMinHeight)
  }

  @Test("The stack asks for the panes' sum, never more than offered while that fits")
  func heightFits() {
    let pane = Tokens.Chart.studyPaneHeight
    let axis = Tokens.Chart.timeAxisHeight
    // Volume and the four indicators on, in a card of 494 points (the 26-point overflow before).
    let offered: CGFloat = 494
    let height = PaneStack.height(available: offered, studies: 5)
    #expect(height <= offered)
    #expect(height == PaneStack.priceHeight(available: offered, studies: 5) + 5 * pane + axis)
    // Offered no height, or an endless one: the usual one.
    let usual = Tokens.Chart.priceUsualHeight + 2 * pane + axis
    #expect(PaneStack.height(available: nil, studies: 2) == usual)
    #expect(PaneStack.height(available: .infinity, studies: 2) == usual)
  }

  @Test func onTheWholeScreenThePriceTakesEverythingTheStudiesLeave() {
    let pane = Tokens.Chart.studyPaneHeight
    let axis = Tokens.Chart.timeAxisHeight
    #expect(PaneStack.priceHeight(available: 900, studies: 2, fills: true) == 900 - 2 * pane - axis)
    #expect(PaneStack.height(available: 900, studies: 2, fills: true) == 900)
    // A short screen with every study on: the price gives way, the stack keeps to the room.
    #expect(PaneStack.height(available: 480, studies: 6, fills: true) == 480)
    // Down to the room the studies and the time axis take themselves.
    let least = 6 * pane + axis
    #expect(PaneStack.height(available: least + 1, studies: 6, fills: true) == least + 1)
    #expect(PaneStack.priceHeight(available: least, studies: 6, fills: true) == 0)
    // Nothing offered: the usual height, never an endless one.
    #expect(PaneStack.height(available: nil, studies: 0, fills: true) == Tokens.Chart.priceUsualHeight + axis)
  }
}
