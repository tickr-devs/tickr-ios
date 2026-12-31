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
    let compact = SymbolsGrid.leastWidth(fastMovers: true, room: room, form: .compact)
    #expect(whole - compact >= SymbolsColumnRoom.Probe.reasonLeast + SymbolsGrid.stageWidth - room.stage)
    // An upright iPad with its sidebar open, less the page's edges.
    #expect(compact <= 796 - Tokens.Space.l * CardArrangement.paddedEdges)
  }

  @Test("With the sidebar open an unfolded iPhone gets the narrow table, and it fits with nothing to scroll to")
  func narrow() async throws {
    let room = try await measuredRoom()
    #expect(room.symbol > 0)
    let page: CGFloat = 595
    let form = SymbolsTableFit.Arrangement.fitting(page, fastMovers: true, room: room)
    #expect(form == .narrow)
    #expect(SymbolsGrid.leastWidth(fastMovers: true, room: room, form: form) <= page)
    for form in [SymbolsTableFit.Arrangement.whole, .compact] {
      let least = SymbolsGrid.leastWidth(fastMovers: true, room: room, form: form)
      #expect(SymbolsTableFit.Arrangement.fitting(least, fastMovers: true, room: room) == form)
    }
  }

  @Test("The narrow table keeps every column: the time under the symbol, the change under the price")
  func narrowKeepsEveryColumn() {
    for fastMovers in [true, false] {
      let fit = SymbolsTableFit(form: .narrow)
      let columns = fit.columns(fastMovers: fastMovers)
      let below = columns.compactMap(fit.below)
      #expect(below == [.time, .change])
      #expect(Set(columns + below) == Set(SymbolsColumn.table(fastMovers: fastMovers)))
      let compact = SymbolsTableFit(form: .compact)
      #expect(compact.columns(fastMovers: fastMovers) == SymbolsColumn.table(fastMovers: fastMovers))
      #expect(compact.columns(fastMovers: fastMovers).compactMap(compact.below).isEmpty)
    }
  }

  @Test("A title answers a tap over its column's whole width, at least as tall as the least control",
    arguments: [SymbolsTableFit.Arrangement.whole, .compact, .narrow])
  func titleTargets(_ form: SymbolsTableFit.Arrangement) {
    let column: CGFloat = 160
    let least: CGFloat = 28
    let fit = SymbolsTableFit(form: form)
    for title in SymbolsColumn.table(fastMovers: true) {
      let view = SymbolsColumnTitle(column: title, fastMovers: true, order: SymbolsOrder(column: title, ascending: false))
        .environment(\.symbolsFit, fit)
      let size = NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: column, height: 0))
      #expect(size.width == column)
      #expect(size.height >= least)
    }
    // Beside two stacked titles a single one is as tall as both.
    #expect(SymbolsTableFit(form: .narrow).titleHeight(.volume)
      == SymbolsTableFit(form: .narrow).titleHeight(.last) + SymbolsTableFit(form: .narrow).titleHeight(.change))
  }

  @Test("A narrow column holds what stands under it, a long symbol with its badge, and its short title")
  func narrowWidths() {
    let room = SymbolsColumnRoom(time: 70, outcome: 160, symbol: 140, badge: 110, stageBelow: 80,
      titles: [.atr: 120], shortTitles: [.atr: 50, .volume: 90, .time: 60], arrow: 10)
    let fit = SymbolsTableFit(room: room, form: .narrow)
    #expect(fit.width(.symbol) == 140 - fit.saved)
    #expect(fit.width(.last) == SymbolsGrid.changeWidth - fit.saved)
    #expect(fit.width(.atr) == SymbolsGrid.atrWidth - fit.saved)
    #expect(fit.width(.volume) == 90 - fit.saved)
    #expect(fit.width(.stage) == 80 - fit.saved)
    #expect(fit.width(.outcome) == nil)
  }

  @Test("The loading rows are no wider than the table's columns, in each of its forms",
    arguments: [SymbolsTableFit.Arrangement.whole, .compact, .narrow])
  func loadingRows(_ form: SymbolsTableFit.Arrangement) async throws {
    let room = try await measuredRoom()
    let least = SymbolsGrid.leastWidth(fastMovers: true, room: room, form: form)
    for index in 0..<6 {
      let row = SymbolsSkeletonRow(index: index, fastMovers: true)
        .environment(\.symbolsFit, SymbolsTableFit(room: room, form: form))
      #expect(NSHostingView(rootView: row.fixedSize()).fittingSize.width <= least + 0.5)
    }
  }

  @Test("The loading detail is as tall as the symbol's own, so the table over it keeps its height")
  func loadingDetail() throws {
    let mover = try #require(try fixture(MoversV1.self, "movers-v1.json").movers.first)
    let row = try #require(try fixture(SymbolsV1.self, "symbols-v1.json").rows.first)
    let line = SymbolsLine(symbol: row.symbol, row: row, mover: mover, positions: nil)
    // As the detail stands under the table of an upright iPad.
    let width: CGFloat = 640
    let panel = SymbolsDetailPanel(line: line).environment(AppModel(baseURL: APIClient.defaultBaseURL))
    let shown = NSHostingView(rootView: panel.frame(width: width)).fittingSize.height
    let loading = NSHostingView(rootView: SymbolsSkeletonDetail().frame(width: width)).fittingSize.height
    #expect(abs(shown - loading) <= 1)
  }

  @Test("The day's line has the same place while it loads, once it is read and where there is none")
  func dayLinePlace() {
    let places = [DayLinePlace(closes: nil, previousClose: nil, loading: true),
      DayLinePlace(closes: [1, 2], previousClose: 1, loading: false),
      DayLinePlace(closes: nil, previousClose: nil, loading: false)]
    for place in places {
      #expect(NSHostingView(rootView: place.frame(width: 300)).fittingSize.height == Tokens.Size.dayLine)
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
    let compact = SymbolsTableFit(room: room, form: .compact)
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

  @Test("The narrow table's figures have their arrow before them, clear of the next title",
    arguments: [SymbolsColumn.last, .change, .atr, .dollars])
  func narrowArrow(_ column: SymbolsColumn) throws {
    let arrow = try blueColumns(in: compactTitle(column, sortedBy: column, form: .narrow)
      .padding(.leading, Tokens.Space.l))
    #expect(CGFloat(try #require(arrow.last)) < Tokens.Space.l)
  }

  @Test("In the narrow table the time's title starts where the symbol's does; a figure's stands at the right",
    arguments: [(SymbolsColumn.time, true), (.symbol, true), (.change, false)])
  func narrowTitleSides(_ column: SymbolsColumn, _ left: Bool) throws {
    let width: CGFloat = 240
    let title = SymbolsColumnTitle(
      column: column, fastMovers: true, order: SymbolsOrder(column: column, ascending: false))
      .environment(\.symbolsFit, SymbolsTableFit(form: .narrow))
      .frame(width: width)
    // The arrow stands beside its title, so it tells the side.
    let arrow = try #require(try blueColumns(in: title).last)
    #expect((CGFloat(arrow) < width / 2) == left)
  }

  @Test("A figure's title of two lines ends at the right in both")
  func twoLineTitle() throws {
    let word = NSHostingView(rootView: SymbolsColumnTitle.LongestWord(column: .dollars, short: true)).fittingSize.width
    let title = SymbolsColumnTitle(
      column: .dollars, fastMovers: true, order: SymbolsOrder(column: .symbol, ascending: true))
      .environment(\.symbolsFit, SymbolsTableFit(form: .narrow))
      .frame(width: word.rounded(.up) + 1)
    let ink = try pixels(of: title) { $0.alpha > 100 }
    let rows = ink.map { $0.y }
    let top = try #require(rows.min())
    let bottom = try #require(rows.max())
    let middle = (top + bottom) / 2
    let firstLine = ink.filter { $0.y < middle }.map { $0.x }
    let secondLine = ink.filter { $0.y > middle }.map { $0.x }
    let first = try #require(firstLine.max())
    let second = try #require(secondLine.max())
    #expect(abs(first - second) <= 2)
  }

  private func compactTitle(
    _ column: SymbolsColumn, sortedBy sorted: SymbolsColumn, form: SymbolsTableFit.Arrangement = .compact
  ) -> some View {
    SymbolsColumnTitle(column: column, fastMovers: true, order: SymbolsOrder(column: sorted, ascending: false))
      .environment(\.symbolsFit, SymbolsTableFit(form: form))
      .fixedSize()
  }

  /// The columns of pixels of `view`, drawn in light, with a clearly blue one: the arrow alone is blue, the
  /// sorted title is nearly black.
  private func blueColumns(in view: some View) throws -> [Int] {
    let blue = try pixels(of: view) { $0.blue - $0.red > 100 }
    return Set(blue.map { $0.x }).sorted()
  }

  /// Where the pixels of `view`, drawn in light, are as `matches` says, from the top left.
  private func pixels(
    of view: some View, where matches: ((red: Int, blue: Int, alpha: Int)) -> Bool
  ) throws -> [(x: Int, y: Int)] {
    let picture = try #require(ImageRenderer(content: view.environment(\.colorScheme, .light)).cgImage)
    let channels = 4
    var bytes = [UInt8](repeating: 0, count: picture.width * picture.height * channels)
    bytes.withUnsafeMutableBytes { buffer in
      CGContext(data: buffer.baseAddress, width: picture.width, height: picture.height, bitsPerComponent: 8,
        bytesPerRow: picture.width * channels, space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
        .draw(picture, in: CGRect(x: 0, y: 0, width: picture.width, height: picture.height))
    }
    var found: [(x: Int, y: Int)] = []
    for y in 0..<picture.height {
      for x in 0..<picture.width {
        let pixel = (y * picture.width + x) * channels
        if matches((red: Int(bytes[pixel]), blue: Int(bytes[pixel + 2]), alpha: Int(bytes[pixel + 3]))) {
          found.append((x: x, y: y))
        }
      }
    }
    return found
  }
}
