import Foundation
import Testing
@testable import TickrKit

@Suite("Drawings on the chart")
struct DrawingBoardTests {
  /// Start of the first test candle.
  static let opening = Date(timeIntervalSince1970: 1_800_000_000)

  /// Ten one-minute candles 20 points wide, the fifth minute missing; prices 0 to 100 over 100 points.
  static func plane(minutes: Double = 1, count: Int = 10) throws -> ChartPlane {
    let length = minutes * 60
    let candles = (0..<count).map { index in
      let start = opening.addingTimeInterval(Double(index >= 5 && minutes == 1 ? index + 1 : index) * length)
      return Candle(
        start: start, end: start.addingTimeInterval(length), open: 45, high: 60, low: 40, close: 55, volume: 1)
    }
    return try #require(ChartPlane(
      candles: candles, origin: 10, step: 20, prices: 0...100, size: CGSize(width: 200, height: 100)))
  }

  static func drawn(_ kind: ChartDrawing.Kind, from: CGPoint, to: CGPoint) throws -> (DrawingBoard, ChartPlane) {
    let plane = try plane()
    var board = DrawingBoard()
    if board.tool != kind { board.choose(kind) }
    let began = board.touch(from, on: plane)
    #expect(began)
    board.drag(to: to, on: plane)
    board.release(on: plane)
    return (board, plane)
  }

  @Test("An end lands on its candle and on a price of it that is near")
  func magnet() throws {
    let plane = try Self.plane()
    let near = plane.anchor(CGPoint(x: 33, y: 44))
    #expect(near.time == Self.opening.addingTimeInterval(60))
    #expect(near.price == 55 || near.price == 60)
    #expect(plane.anchor(CGPoint(x: 33, y: 10)).price == 90)
    #expect(plane.anchor(CGPoint(x: 900, y: 10)).time == Self.opening.addingTimeInterval(600))
  }

  @Test("A drawing keeps its time and price at another candle length, and has no place off the candles")
  func places() throws {
    let anchor = ChartDrawing.Anchor(time: Self.opening.addingTimeInterval(360), price: 50)
    #expect(try Self.plane().point(anchor) == CGPoint(x: 110, y: 50))
    #expect(try Self.plane(minutes: 5, count: 3).point(anchor) == CGPoint(x: 30, y: 50))
    // The minute without trades reads as the candle before it.
    #expect(try Self.plane().point(.init(time: Self.opening.addingTimeInterval(300), price: 50))?.x == 90)
    #expect(try Self.plane().point(.init(time: Self.opening.addingTimeInterval(-60), price: 50)) == nil)
    #expect(try Self.plane().point(.init(time: Self.opening.addingTimeInterval(660), price: 50)) == nil)
  }

  @Test("A finished drawing is selected and the next touch adds none", arguments: ChartDrawing.Kind.allCases)
  func draws(kind: ChartDrawing.Kind) throws {
    var (board, plane) = try Self.drawn(kind, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    #expect(board.shown.map(\.kind) == [kind])
    #expect(board.selected != nil && board.tool == nil && board.canUndo)
    #expect((board.selected?.width == 12) == (kind == .channel))
    let tookEmpty = board.touch(CGPoint(x: 190, y: 95), on: plane)
    #expect(!tookEmpty)
    #expect(board.shown.count == 1 && board.selection == nil)
    board.undo()
    #expect(board.shown.isEmpty && !board.canUndo)
  }

  @Test("A tap draws nothing, but puts a level")
  func tap() throws {
    let place = CGPoint(x: 30, y: 10)
    let (line, _) = try Self.drawn(.trend, from: place, to: place)
    #expect(line.isEmpty && !line.canUndo && line.tool == .trend)
    let (level, plane) = try Self.drawn(.level, from: place, to: place)
    #expect(level.shown.first?.start.price == 90)
    #expect(level.shown.first.map { plane.part(of: $0, at: CGPoint(x: 180, y: 12)) } == .whole)
  }

  @Test("A drawing moves as a whole by candles and price, and stops at the last candle")
  func moves() throws {
    var (board, plane) = try Self.drawn(.trend, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    let first = try #require(board.selected)
    let tookLine = board.touch(CGPoint(x: 70, y: 15), on: plane)
    #expect(tookLine)
    board.drag(to: CGPoint(x: 110, y: 25), on: plane)
    board.release(on: plane)
    let moved = try #require(board.selected)
    #expect(plane.point(moved.start) == CGPoint(x: 70, y: 20))
    #expect(plane.point(moved.end) == CGPoint(x: 150, y: 30))
    let tookAgain = board.touch(CGPoint(x: 110, y: 25), on: plane)
    #expect(tookAgain)
    board.drag(to: CGPoint(x: 190, y: 25), on: plane)
    board.release(on: plane)
    #expect(board.selected == moved)
    board.undo()
    #expect(board.shown == [first])
  }

  @Test("An end is taken before the line, and a channel's second line by its own handle")
  func parts() throws {
    let (board, plane) = try Self.drawn(.channel, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 150, y: 10))
    let channel = try #require(board.selected)
    #expect(plane.part(of: channel, at: CGPoint(x: 35, y: 12)) == .start)
    #expect(plane.part(of: channel, at: CGPoint(x: 90, y: 22)) == .width)
    #expect(plane.part(of: channel, at: CGPoint(x: 120, y: 22)) == .whole)
    #expect(plane.part(of: channel, at: CGPoint(x: 90, y: 80)) == nil)
  }

  @Test("A ray runs on to the plot's side")
  func ray() throws {
    let (board, plane) = try Self.drawn(.ray, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    let line = try #require(board.selected.flatMap { plane.lines($0).first })
    #expect(line.to.x == 200)
    #expect(abs(line.to.y - 31.25) < 0.001)
  }

  @Test("Minute and daily candles keep their own drawings, and deleting all is undone at once")
  func scales() throws {
    var (board, _) = try Self.drawn(.trend, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    board.recolor(.blue)
    #expect(board.selected?.ink == .blue)
    board.show(.days)
    #expect(board.isEmpty)
    board.show(.minutes)
    board.deleteAll()
    #expect(board.isEmpty)
    board.undo()
    #expect(board.shown.map(\.ink) == [.blue])
    board.toggleHidden()
    #expect(board.shown.isEmpty && !board.isEmpty)
  }

  @Test("Drawings are read back by symbol; an unknown kind is left out")
  func stored() throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = DrawingStore(defaults: defaults)
    let (board, _) = try Self.drawn(.area, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    try store.save(board.sheet, of: "ABCD")
    #expect(store.sheet(of: "ABCD") == board.sheet)
    #expect(store.sheet(of: "WXYZ") == DrawingBoard.Sheet())
    let json = try #require(String(bytes: try JSONEncoder().encode(board.sheet), encoding: .utf8))
    let newer = json.replacingOccurrences(of: "\"area\"", with: "\"pitchfork\"")
    #expect(try JSONDecoder().decode(DrawingBoard.Sheet.self, from: Data(newer.utf8)) == DrawingBoard.Sheet())
    try store.save(DrawingBoard.Sheet(), of: "ABCD")
    #expect(defaults.data(forKey: DrawingStore.keyPrefix + "ABCD") == nil)
  }
}
