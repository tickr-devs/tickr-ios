import CoreGraphics
import Testing
@testable import TickrScreens

@Suite @MainActor struct SymbolsRoomTests {
  @Test("The window's first width keeps the detail beside the table on every tab, as on the board")
  func firstWindow() {
    let screen = TickrMacApp.defaultWidth - RootView.sidebarIdeal
    #expect(SymbolsView.showsDetailBeside(screen: screen, fastMovers: false))
    #expect(SymbolsView.showsDetailBeside(screen: screen, fastMovers: true))
  }

  @Test("An unfolded iPhone and an upright iPad with its sidebar put the detail under the table",
    arguments: [CGFloat(865), 854])
  func narrowScreens(_ screen: CGFloat) {
    #expect(!SymbolsView.showsDetailBeside(screen: screen, fastMovers: false))
    #expect(!SymbolsView.showsDetailBeside(screen: screen, fastMovers: true))
  }
}
