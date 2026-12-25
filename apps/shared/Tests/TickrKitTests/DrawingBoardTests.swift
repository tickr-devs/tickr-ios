import Foundation
import Testing
@testable import TickrKit

@Suite("Drawings on the chart")
struct DrawingBoardTests {
  /// Start of the first test candle.
  static let opening = Date(timeIntervalSince1970: 1_800_000_000)

  /// Ten one-minute candles 20 points wide unless told, the fifth minute missing; prices 0 to 100 over 100 points.
  static func plane(minutes: Double = 1, count: Int = 10, step: Double = 20) throws -> ChartPlane {
    let length = minutes * 60
    let candles = (0..<count).map { index in
      let start = opening.addingTimeInterval(Double(index >= 5 && minutes == 1 ? index + 1 : index) * length)
      return Candle(
        start: start, end: start.addingTimeInterval(length), open: 45, high: 60, low: 40, close: 55, volume: 1)
    }
    return try #require(ChartPlane(
      candles: candles, origin: 10, step: step, prices: 0...100, size: CGSize(width: 200, height: 100)))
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
    let close = plane.anchor(CGPoint(x: 33, y: 44))
    #expect(close.time == Self.opening.addingTimeInterval(60) && close.price == 55)
    #expect(plane.anchor(CGPoint(x: 33, y: 41)).price == 60)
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
    // A tremble over a candle's edge, or into the magnet's reach, is still a tap.
    let overEdge = try Self.drawn(.trend, from: CGPoint(x: 19.5, y: 10), to: CGPoint(x: 20.5, y: 10))
    let intoMagnet = try Self.drawn(.trend, from: CGPoint(x: 30, y: 27.5), to: CGPoint(x: 30, y: 28.5))
    #expect(overEdge.0.isEmpty && intoMagnet.0.isEmpty)
  }

  @Test("A touch that draws nothing, or that the system takes, leaves hidden drawings hidden")
  func staysHidden() throws {
    var (board, plane) = try Self.drawn(.trend, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    board.toggleHidden()
    board.choose(.trend)
    let holds = board.touch(CGPoint(x: 150, y: 80), on: plane)
    #expect(holds && !board.hidden)
    board.release(on: plane)
    #expect(board.hidden && !board.isEmpty)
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
    // Four candles on, where two are free; the price follows all the same.
    board.drag(to: CGPoint(x: 190, y: 35), on: plane)
    board.release(on: plane)
    let last = try #require(board.selected)
    #expect(plane.point(last.start) == CGPoint(x: 110, y: 30))
    #expect(plane.point(last.end) == CGPoint(x: 190, y: 40))
    board.undo()
    board.undo()
    #expect(board.shown == [first])
  }

  @Test("A drawing moved on longer candles keeps its place inside them")
  func movesOnLongCandles() throws {
    var (board, _) = try Self.drawn(.trend, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    let long = try Self.plane(minutes: 5, count: 3, step: 60)
    let first = try #require(board.selected)
    let tookLine = board.touch(CGPoint(x: 40, y: 15), on: long)
    #expect(tookLine)
    board.drag(to: CGPoint(x: 40, y: 25), on: long)
    #expect(board.selected?.start == .init(time: first.start.time, price: first.start.price - 10))
    #expect(board.selected?.end == .init(time: first.end.time, price: first.end.price - 10))
    board.drag(to: CGPoint(x: 100, y: 15), on: long)
    #expect(board.selected?.start.time == first.start.time.addingTimeInterval(300))
    #expect(board.selected?.end.time == first.end.time.addingTimeInterval(300))
    board.release(on: long)
    // An end that stays on its candle keeps its time too.
    let tookEnd = board.touch(CGPoint(x: 130, y: 20), on: long)
    #expect(tookEnd)
    board.drag(to: CGPoint(x: 128, y: 5), on: long)
    #expect(board.selected?.end == .init(time: first.end.time.addingTimeInterval(300), price: 95))
  }

  @Test("A time after its candle's end is held inside the candle it moves to")
  func heldInside() throws {
    let plane = try Self.plane()
    // The minute without trades, read as the candle before it.
    let anchor = ChartDrawing.Anchor(time: Self.opening.addingTimeInterval(300), price: 50)
    let line = ChartDrawing(kind: .trend, ink: .cyan, start: anchor, end: anchor)
    let moved = try #require(plane.moved(line, candles: 1, price: 0))
    #expect(plane.point(moved.start)?.x == 110)
  }

  @Test("Each end and a channel's width follow the finger alone")
  func dragsParts() throws {
    var (board, plane) = try Self.drawn(.channel, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 150, y: 10))
    let channel = try #require(board.selected)
    func drag(_ from: CGPoint, _ to: CGPoint) {
      _ = board.touch(from, on: plane)
      board.drag(to: to, on: plane)
      board.release(on: plane)
    }
    drag(CGPoint(x: 90, y: 22), CGPoint(x: 90, y: 40))
    #expect(board.selected?.width == 30)
    #expect(board.selected?.start == channel.start && board.selected?.end == channel.end)
    drag(CGPoint(x: 30, y: 10), CGPoint(x: 50, y: 20))
    #expect(board.selected.flatMap { plane.point($0.start) } == CGPoint(x: 50, y: 20))
    #expect(board.selected?.end == channel.end && board.selected?.width == 30)
    drag(CGPoint(x: 150, y: 10), CGPoint(x: 190, y: 5))
    #expect(board.selected.flatMap { plane.point($0.end) } == CGPoint(x: 190, y: 5))
    #expect(board.selected.flatMap { plane.point($0.start) } == CGPoint(x: 50, y: 20))
  }

  @Test("A move the system takes puts the drawing back and adds no step to undo")
  func cancelsMove() throws {
    var (board, plane) = try Self.drawn(.trend, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    let first = board.shown
    _ = board.touch(CGPoint(x: 70, y: 15), on: plane)
    board.drag(to: CGPoint(x: 110, y: 40), on: plane)
    #expect(board.shown != first)
    board.cancel()
    #expect(board.shown == first && !board.isHeld)
    board.undo()
    #expect(board.isEmpty && !board.canUndo)
  }

  @Test("A drawing deleted while another finger holds it stays deleted")
  func deletesHeld() throws {
    var (board, plane) = try Self.drawn(.trend, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    let first = board.shown
    _ = board.touch(CGPoint(x: 70, y: 15), on: plane)
    board.drag(to: CGPoint(x: 110, y: 40), on: plane)
    board.deleteSelected()
    board.drag(to: CGPoint(x: 130, y: 40), on: plane)
    board.release(on: plane)
    #expect(board.isEmpty)
    board.undo()
    #expect(board.shown == first)
    // The other buttons take the press too, and the release after it changes nothing.
    _ = board.touch(CGPoint(x: 70, y: 15), on: plane)
    board.drag(to: CGPoint(x: 110, y: 40), on: plane)
    board.recolor(.orange)
    board.release(on: plane)
    #expect(board.shown.map(\.ink) == [.orange] && board.shown.map(\.start) == first.map(\.start))
  }

  @Test("Undo goes back a limited number of steps")
  func undoLimit() throws {
    var (board, _) = try Self.drawn(.trend, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    for step in 0...DrawingBoard.undoDepth { board.recolor(step.isMultiple(of: 2) ? .blue : .amber) }
    var steps = 0
    while board.canUndo {
      board.undo()
      steps += 1
    }
    #expect(steps == DrawingBoard.undoDepth && board.shown.count == 1)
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
    let place = ChartDrawing.Anchor(time: Self.opening, price: 50)
    let still = try #require(plane.lines(ChartDrawing(kind: .ray, ink: .cyan, start: place, end: place)).first)
    #expect(still.to == still.from)
  }

  @Test("Minute and daily candles keep their own drawings, and deleting all is undone at once")
  func scales() throws {
    var (board, _) = try Self.drawn(.trend, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    board.recolor(.blue)
    #expect(board.selected?.ink == .blue)
    board.show(.days)
    #expect(board.isEmpty && !board.canUndo)
    board.undo()
    board.show(.minutes)
    #expect(board.canUndo && board.shown.count == 1)
    board.deleteAll()
    #expect(board.isEmpty)
    board.undo()
    #expect(board.shown.map(\.ink) == [.blue])
    board.toggleHidden()
    #expect(board.shown.isEmpty && !board.isEmpty)
  }

  @Test("Drawings are read back by symbol; one of a newer kind is not shown and stays stored")
  func stored() throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let store = DrawingStore(defaults: defaults)
    let (board, _) = try Self.drawn(.area, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    try store.save(board.sheet, of: "ABCD")
    #expect(try store.sheet(of: "ABCD") == board.sheet)
    #expect(try store.sheet(of: "WXYZ") == DrawingBoard.Sheet())
    let json = try #require(String(bytes: try JSONEncoder().encode(board.sheet), encoding: .utf8))
    let newer = json.replacingOccurrences(of: "\"area\"", with: "\"pitchfork\"")
    let key = DrawingStore.keyPrefix + "ABCD"
    defaults.set(Data(newer.utf8), forKey: key)
    var sheet = try store.sheet(of: "ABCD")
    #expect(sheet.minutes.isEmpty)
    let (other, _) = try Self.drawn(.trend, from: CGPoint(x: 30, y: 10), to: CGPoint(x: 110, y: 20))
    sheet.minutes = other.sheet.minutes
    try store.save(sheet, of: "ABCD")
    #expect(try store.sheet(of: "ABCD") == sheet)
    let kept = try #require(defaults.data(forKey: key).flatMap { String(bytes: $0, encoding: .utf8) })
    #expect(kept.contains("\"pitchfork\"") && kept.contains("\"trend\""))
    try store.save(DrawingBoard.Sheet(), of: "ABCD")
    #expect(defaults.data(forKey: key) == nil)
    defaults.set(Data("{}".utf8), forKey: key)
    #expect(throws: DrawingStore.Unreadable(symbol: "ABCD")) { try store.sheet(of: "ABCD") }
  }
}
