import AppKit
import SwiftUI
import Testing
import TickrDesign
import TickrKit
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

  @Test("The compact table fits a screen that cannot hold the reasons and the stages' names beside")
  func compact() async throws {
    let room = try await measuredRoom()
    #expect(room.badge > 0)
    #expect(room.stageBelow > 0)
    #expect(room.arrow > 0)
    #expect(room.stageBelow < room.stage)
    let whole = SymbolsGrid.leastWidth(fastMovers: true, room: room)
    let compact = SymbolsGrid.leastWidth(fastMovers: true, room: room, compact: true)
    #expect(whole - compact >= SymbolsColumnRoom.Probe.reasonLeast + SymbolsGrid.stageWidth - room.stage)
    // An upright iPad with its sidebar open, less the page's edges.
    #expect(compact <= 796 - Tokens.Space.l * CardArrangement.paddedEdges)
  }

  @Test("The loading rows of the compact table are no wider than its columns")
  func loadingRows() async throws {
    let room = try await measuredRoom()
    let least = SymbolsGrid.leastWidth(fastMovers: true, room: room, compact: true)
    for index in 0..<6 {
      let row = SymbolsSkeletonRow(index: index, fastMovers: true)
        .environment(\.symbolsFit, SymbolsTableFit(room: room, compact: true))
      #expect(NSHostingView(rootView: row.fixedSize()).fittingSize.width <= least + 0.5)
    }
  }

  @Test("A column is as wide as its title's longest word and its widest stage, never narrower than the design's")
  func longWords() async throws {
    let measured = try await measuredRoom()
    for column in SymbolsColumn.allCases where SymbolsGrid.width(column) != nil {
      #expect(try #require(measured.titles[column]) > 0, "\(column)")
    }
    let long = SymbolsGrid.atrWidth + 40
    let room = SymbolsColumnRoom(time: 70, outcome: 160, badge: 90, stage: 150, stageBelow: 80,
      titles: [.atr: long - 10, .last: 1], arrow: 10)
    let fit = SymbolsTableFit(room: room)
    #expect(fit.width(.atr) == long - 10)
    #expect(fit.arrowInGap(.atr), "A word as wide as its column leaves the sort's arrow the gap after it")
    #expect(!fit.arrowInGap(.last))
    #expect(fit.width(.last) == SymbolsGrid.lastWidth)
    #expect(fit.width(.stage) == 150)
    let compact = SymbolsTableFit(room: room, compact: true)
    #expect(compact.width(.stage) == 80)
    #expect(compact.width(.atr) == long - 10)
    #expect(compact.arrowInGap(.last))
    #expect(SymbolsTableFit().width(.atr) == SymbolsGrid.atrWidth)
    let design = SymbolsGrid.leastWidth(fastMovers: true, room: SymbolsColumnRoom(time: 70, outcome: 160))
    #expect(SymbolsGrid.leastWidth(fastMovers: true, room: room) == design + 30 + 150 - SymbolsGrid.stageWidth)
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

  @Test("The compact table's sort arrow stands after its title, over none of its letters")
  func compactArrow() throws {
    let word = NSHostingView(rootView: compactTitle(.atr, sortedBy: .last)).fittingSize.width
    let arrow = try blueColumns(in: compactTitle(.atr, sortedBy: .atr).padding(.trailing, Tokens.Space.l))
    #expect(CGFloat(try #require(arrow.first)) >= word.rounded(.down))
  }

  @Test("The time's title is the last, so its arrow stands before it, clear of the card's edge and of its letters")
  func compactArrowAtTheEdge() throws {
    let arrow = try blueColumns(in: compactTitle(.time, sortedBy: .time).padding(.leading, Tokens.Space.l))
    #expect(CGFloat(try #require(arrow.last)) < Tokens.Space.l)
  }

  private func compactTitle(_ column: SymbolsColumn, sortedBy sorted: SymbolsColumn) -> some View {
    SymbolsColumnTitle(column: column, fastMovers: true, order: SymbolsOrder(column: sorted, ascending: false))
      .environment(\.symbolsFit, SymbolsTableFit(compact: true))
      .fixedSize()
  }

  /// The columns of pixels of `view`, drawn in light, with a clearly blue one: the arrow alone is blue, the
  /// sorted title is nearly black.
  private func blueColumns(in view: some View) throws -> [Int] {
    let picture = try #require(ImageRenderer(content: view.environment(\.colorScheme, .light)).cgImage)
    let channels = 4, clearly = 100
    var pixels = [UInt8](repeating: 0, count: picture.width * picture.height * channels)
    pixels.withUnsafeMutableBytes { bytes in
      CGContext(data: bytes.baseAddress, width: picture.width, height: picture.height, bitsPerComponent: 8,
        bytesPerRow: picture.width * channels, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
        .draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
    }
    return (0..<picture.width).filter { x in
      (0..<picture.height).contains { y in
        let pixel = (y * picture.width + x) * channels
        return Int(pixels[pixel + 2]) - Int(pixels[pixel]) > clearly
      }
    }
  }
}
