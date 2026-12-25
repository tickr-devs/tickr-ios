import FactoryTesting
import Foundation
import Testing
@testable import TickrKit

/// The chart's drawings by symbol: each keeps its own, on the device once the finger is up.
@MainActor
@Suite(.container)
struct DrawingSessionTests {
  static let size = CGSize(width: 100, height: 100)

  private let defaults: UserDefaults
  private let store: DrawingStore
  private let plane: ChartPlane

  init() throws {
    let name = "DrawingSessionTests.\(UUID().uuidString)"
    defaults = try #require(UserDefaults(suiteName: name))
    store = DrawingStore(defaults: defaults)
    Container.shared.drawingStore.register { DrawingStore(defaults: UserDefaults(suiteName: name)!) }
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let candles = (0..<10).map { index in
      Candle(start: start.addingTimeInterval(Double(index) * 60), end: start.addingTimeInterval(Double(index + 1) * 60),
        open: 5, high: 6, low: 4, close: 5, volume: 1)
    }
    plane = try #require(ChartPlane(candles: candles, origin: 5, step: 10, prices: 0...10, size: Self.size))
  }

  private func level(_ session: DrawingSession, at height: Double) {
    if session.board.tool != .level { session.board.choose(.level) }
    _ = session.board.touch(CGPoint(x: 50, y: height), on: plane)
  }

  @Test("A drawing is kept once the finger is up, and comes back with its symbol")
  func keeps() throws {
    let session = DrawingSession()
    session.show("ABCD", .m1)
    session.open()
    level(session, at: 90)
    #expect(try store.sheet(of: "ABCD") == DrawingBoard.Sheet())
    session.board.release(on: plane)
    let drawn = session.board.sheet
    #expect(drawn.minutes.count == 1)
    #expect(try store.sheet(of: "ABCD") == drawn)
    session.show("WXYZ", .m1)
    #expect(session.isOpen && session.board.isEmpty)
    session.show("ABCD", .m1)
    #expect(session.board.sheet == drawn)
  }

  @Test("Undo and Delete reach the device; daily candles keep their own drawings")
  func changes() throws {
    let session = DrawingSession()
    session.show("ABCD", .m1)
    session.open()
    level(session, at: 90)
    session.board.release(on: plane)
    session.show("ABCD", .d1)
    #expect(session.board.shown.isEmpty)
    session.show("ABCD", .m5)
    #expect(session.board.shown.count == 1)
    session.board.deleteAll()
    #expect(try store.sheet(of: "ABCD") == DrawingBoard.Sheet())
    session.board.undo()
    #expect(try store.sheet(of: "ABCD").minutes.count == 1)
  }

  @Test("The tool opens only on a symbol, shows hidden drawings and lets go of everything on Done")
  func openAndClose() {
    let session = DrawingSession()
    session.open()
    #expect(!session.isOpen)
    session.show("ABCD", .m1)
    level(session, at: 90)
    session.board.release(on: plane)
    session.board.toggleHidden()
    session.open()
    #expect(session.isOpen && !session.board.hidden)
    session.close()
    #expect(!session.isOpen && session.board.selected == nil && session.board.shown.count == 1)
  }

  @Test("A tap on a drawing leaves it chosen, a tap beside every drawing lets it go")
  func taps() {
    let session = DrawingSession()
    session.show("ABCD", .m1)
    session.open()
    session.plane = plane
    session.corner = CGPoint(x: 30, y: 200)
    level(session, at: 90)
    session.board.release(on: plane)
    session.tap(CGPoint(x: 80, y: 292))
    #expect(session.board.selected != nil)
    session.tap(CGPoint(x: 80, y: 220))
    #expect(session.board.selected == nil && session.board.shown.count == 1)
  }

  @Test("Choosing the chosen kind again puts it away, so a touch beside the drawings is the chart's")
  func putsAway() {
    var board = DrawingBoard()
    board.choose(.trend)
    #expect(board.tool == nil)
    let holds = board.touch(CGPoint(x: 50, y: 10), on: plane)
    #expect(!holds && board.isEmpty)
  }

  @Test("The tool closes when its symbol goes away")
  func closesWithoutSymbol() {
    let session = DrawingSession()
    session.show("ABCD", .m1)
    session.open()
    session.show(nil, .m1)
    #expect(!session.isOpen && session.symbol == nil)
  }

  @Test("A drawing the device cannot keep goes; the tool, the hidden mark and the earlier steps stay")
  func notKept() throws {
    let session = DrawingSession()
    session.show("ABCD", .m1)
    session.open()
    level(session, at: 90)
    session.board.release(on: plane)
    let kept = session.board.sheet
    level(session, at: .nan)
    session.board.release(on: plane)
    #expect(session.board.sheet == kept && session.isOpen)
    #expect(try store.sheet(of: "ABCD") == kept)
    session.board.undo()
    #expect(session.board.isEmpty && !session.board.canUndo)
  }

  @Test("Stored drawings that cannot be read keep the tool closed and are not written over")
  func unreadable() throws {
    let key = DrawingStore.keyPrefix + "ABCD", stored = Data("{}".utf8)
    defaults.set(stored, forKey: key)
    let session = DrawingSession()
    session.show("WXYZ", .m1)
    session.open()
    session.show("ABCD", .m1)
    #expect(!session.isOpen && session.unreadable == .init(symbol: "ABCD"))
    session.open()
    #expect(!session.isOpen)
    level(session, at: 90)
    session.board.release(on: plane)
    #expect(defaults.data(forKey: key) == stored)
    session.show("WXYZ", .m1)
    #expect(session.unreadable == nil)
  }
}
