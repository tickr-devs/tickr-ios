import AppKit
import SwiftUI
import Testing
import TickrDesign
@testable import TickrScreens

@Suite @MainActor struct SymbolsRoomTests {
  /// Holds what the probe measured.
  @Observable final class Measured { var room: SymbolsColumnRoom? }

  /// The probe's own drawing, with a binding to `measured`.
  private struct Host: View {
    @Bindable var measured: Measured
    var body: some View { SymbolsColumnRoom.Probe(room: $measured.room) }
  }

  /// The two columns' widths as the Mac draws them in the test's language.
  private func measuredRoom() async throws -> SymbolsColumnRoom {
    let measured = Measured()
    let view = NSHostingView(rootView: Host(measured: measured))
    view.frame = CGRect(origin: .zero, size: view.fittingSize)
    view.layoutSubtreeIfNeeded()
    await Task.yield()
    return try #require(measured.room)
  }

  @Test("The window's first width keeps the detail beside the table on every tab, as on the board")
  func firstWindow() async throws {
    let room = try await measuredRoom()
    #expect(room.time > 0)
    #expect(room.outcome > 0)
    let screen = TickrMacApp.defaultWidth - RootView.sidebarIdeal
    #expect(SymbolsView.showsDetailBeside(screen: screen, fastMovers: false, room: room))
    #expect(SymbolsView.showsDetailBeside(screen: screen, fastMovers: true, room: room))
  }

  @Test("An unfolded iPhone and an upright iPad with its sidebar put the detail under the table",
    arguments: [CGFloat(865), 854])
  func narrowScreens(_ screen: CGFloat) async throws {
    let room = try await measuredRoom()
    #expect(!SymbolsView.showsDetailBeside(screen: screen, fastMovers: false, room: room))
    #expect(!SymbolsView.showsDetailBeside(screen: screen, fastMovers: true, room: room))
  }

  @Test("With the reasons under the badges the table fits a screen that cannot hold them beside")
  func reasonsBelow() async throws {
    let room = try await measuredRoom()
    #expect(room.badge > 0)
    let beside = SymbolsGrid.leastWidth(fastMovers: true, room: room)
    let below = SymbolsGrid.leastWidth(fastMovers: true, room: room, reasonsBelow: true)
    #expect(beside - below >= SymbolsColumnRoom.Probe.reasonLeast)
    #expect(below == SymbolsGrid.leastWidth(fastMovers: true, room: SymbolsColumnRoom(time: room.time, outcome: room.badge)))
  }

  @Test("A wider badge or clock (a longer language, a larger text size) moves the detail under the table")
  func followsTheContent() {
    let room = SymbolsColumnRoom(time: 70, outcome: 160)
    let screen = Tokens.Space.l * CardArrangement.paddedEdges + SymbolsView.detailWidth + Tokens.Space.m
      + SymbolsGrid.leastWidth(fastMovers: false, room: room)
    #expect(SymbolsView.showsDetailBeside(screen: screen, fastMovers: false, room: room))
    for wider in [SymbolsColumnRoom(time: 70, outcome: 161), SymbolsColumnRoom(time: 71, outcome: 160)] {
      #expect(!SymbolsView.showsDetailBeside(screen: screen, fastMovers: false, room: wider))
    }
  }
}
