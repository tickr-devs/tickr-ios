import CoreGraphics
import Foundation
import Testing
@testable import TickrKit

/// Where a touch takes a drawing, and where its words stand, on a plot of 200 by 100 points whose
/// prices run from 0 to 100.
@Suite("Places of the drawings' touches and words")
struct DrawingPlacesTests {
  private static func drawing(_ kind: ChartDrawing.Kind, width: Double = 0) -> ChartDrawing {
    let start = DrawingBoardTests.opening
    return ChartDrawing(
      kind: kind, ink: .cyan, start: .init(time: start.addingTimeInterval(60), price: 90),
      end: .init(time: start.addingTimeInterval(420), price: kind == .channel ? 90 : 10), width: width)
  }

  @Test("The layer takes exactly the touches that take a part", arguments: ChartDrawing.Kind.allCases)
  func reachIsThePart(kind: ChartDrawing.Kind) throws {
    let plane = try DrawingBoardTests.plane(), drawing = Self.drawing(kind, width: 60)
    let reach = plane.reach(of: drawing)
    for x in stride(from: 1.0, to: 200, by: 7) {
      for y in stride(from: 1.0, to: 100, by: 7) {
        let point = CGPoint(x: x, y: y)
        #expect(reach.contains(point) == (plane.part(of: drawing, at: point) != nil))
      }
    }
  }

  @Test("A Fibonacci is taken between its lines, a channel is not, and a level only at its line")
  func insides() throws {
    let plane = try DrawingBoardTests.plane()
    // Ten times as tall: its retracements stand farther apart than their lines reach.
    let tall = try #require(ChartPlane(candles: plane.candles, origin: 10, step: 20, prices: 0...100,
      size: CGSize(width: 200, height: 1_000)))
    #expect(tall.part(of: Self.drawing(.fibonacci), at: CGPoint(x: 90, y: tall.y(80))) == .whole)
    #expect(plane.part(of: Self.drawing(.channel, width: 60), at: CGPoint(x: 60, y: 40)) == nil)
    let level = Self.drawing(.level)
    #expect(plane.part(of: level, at: CGPoint(x: 100, y: 10 + ChartPlane.lineReach - 1)) == .whole)
    #expect(plane.part(of: level, at: CGPoint(x: 100, y: 10 + ChartPlane.lineReach + 1)) == nil)
  }

  @Test("A level's tag moves the shortest way clear of the tags on the scale and of other levels'")
  func levelTags() throws {
    let plane = try DrawingBoardTests.plane()
    #expect(plane.tagPlaces([50], clearOf: [], height: 20) == [50])
    #expect(plane.tagPlaces([50, 50], clearOf: [45], height: 20) == [65, 25])
    #expect(plane.tagPlaces([100, 120], clearOf: [], height: 20) == [10, nil])
    #expect(plane.tagPlaces([50], clearOf: [10, 30, 50, 70, 90], height: 20) == [nil])
    // The touched candle's tag hides those under it and moves none.
    #expect(plane.tagPlaces([50, 50, 90], clearOf: [], touched: 65, height: 20) == [nil, 30, 10])
  }

  @Test("A Fibonacci's words stay whole inside the plot at each of its edges")
  func wordsInside() throws {
    let plane = try DrawingBoardTests.plane(), words = CGSize(width: 60, height: 12)
    func place(_ left: Double, _ right: Double, _ y: Double) -> CGRect? {
      plane.namePlaces([(CGPoint(x: left, y: y), CGPoint(x: right, y: y))], words: [words], margin: 4)[0]
    }
    #expect(place(30, 110, 50) == CGRect(x: 34, y: 38, width: 60, height: 12))
    #expect(place(170, 190, 50) == CGRect(x: 140, y: 38, width: 60, height: 12))
    #expect(place(-50, 110, 50) == CGRect(x: 4, y: 38, width: 60, height: 12))
    #expect(place(30, 110, 5) == CGRect(x: 34, y: 5, width: 60, height: 12))
    #expect(place(-50, -10, 50) == nil && place(30, 110, 120) == nil)
  }

  @Test("Words that would cover others are left out, those of the ends last")
  func wordsApart() throws {
    let plane = try DrawingBoardTests.plane()
    let lines = [50.0, 48, 46, 44, 42, 40, 30].map { (from: CGPoint(x: 30, y: $0), to: CGPoint(x: 110, y: $0)) }
    let places = plane.namePlaces(lines, words: lines.map { _ in CGSize(width: 60, height: 12) }, margin: 4)
    #expect(places.map { $0 != nil } == [true, false, false, false, false, false, true])
  }
}
