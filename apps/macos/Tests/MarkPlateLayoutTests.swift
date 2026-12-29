#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation
import Testing
@testable import TickrScreens

@Suite("Chart plates placed apart")
struct MarkPlateLayoutTests {
  /// A plot of 400 by 300 points, plates of 80 by 16, 4 points from the mark, 2 between plates.
  let frame = CGRect(x: 0, y: 0, width: 400, height: 300)
  let size = CGSize(width: 80, height: 16)
  let offset: CGFloat = 4
  let gap: CGFloat = 2

  private func place(
    _ items: [MarkPlateLayout.Item], candles: [CGRect] = [], glyphs: [CGRect] = []
  ) -> [Int: CGPoint] {
    MarkPlateLayout.place(items, avoiding: .init(candles: candles, glyphs: glyphs), in: frame, offset: offset, gap: gap)
  }

  @Test("A plate sits on its own side of its mark")
  func ownSide() throws {
    let centres = place([
      .init(id: 0, anchor: CGPoint(x: 100, y: 150), size: size, side: .above),
      .init(id: 1, anchor: CGPoint(x: 300, y: 150), size: size, side: .below),
    ])
    #expect(try #require(centres[0]) == CGPoint(x: 100, y: 150 - offset - size.height / 2))
    #expect(try #require(centres[1]) == CGPoint(x: 300, y: 150 + offset + size.height / 2))
  }

  @Test("A plate stays near its mark on a line that leaves no clear place beside it, never far along the line")
  func alongALine() throws {
    // A steep stretch covers everything within reach of the mark; past x 200 the line is flat and clear.
    let line = stride(from: 0, to: 400, by: 10).map { x in
      x < 200 ? CGRect(x: x, y: 60, width: 10, height: 180) : CGRect(x: x, y: 150, width: 10, height: 1)
    }
    let mark = CGPoint(x: 100, y: 150)
    func distance(_ obstacles: MarkPlateLayout.Obstacles) throws -> CGFloat {
      let centres = MarkPlateLayout.place([.init(id: 0, anchor: mark, size: size, side: .above)],
        avoiding: obstacles, in: frame, offset: offset, gap: gap)
      return reach(try #require(centres[0]), from: mark)
    }
    #expect(try distance(.init(line: line)) <= MarkPlateLayout.reach)
    // The same pieces taken for candles let it go: what lies behind a candle counts as near.
    #expect(try distance(.init(candles: line)) > MarkPlateLayout.reach)
  }

  @Test("A line of closes is kept clear of between its closes too, from the lower to the higher")
  func piecesOfALine() {
    let start = Date(timeIntervalSinceReferenceDate: 0)
    let closes = [10.0, 12, 11].enumerated().map { (time: start.addingTimeInterval(Double($0.offset) * 60), price: $0.element) }
    let pieces = ChartMarkPlates.pieces(of: closes)
    #expect(pieces.map(\.low) == [10, 11])
    #expect(pieces.map(\.high) == [12, 12])
    #expect(pieces.map(\.start) == closes.dropLast().map(\.time))
    #expect(pieces.map(\.end) == closes.dropFirst().map(\.time))
  }

  @Test("A plate keeps clear of a line's label already drawn")
  func reservedLabel() throws {
    // A stop line's label right under a decision's mark: the plate takes the space above it.
    let label = CGRect(x: 60, y: 154, width: 80, height: 16)
    let centres = MarkPlateLayout.place(
      [.init(id: 0, anchor: CGPoint(x: 100, y: 150), size: size, side: .below)],
      avoiding: .init(), in: frame, offset: offset, gap: gap, reserved: [label])
    let centre = try #require(centres[0])
    let plate = CGRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height)
    let shared = plate.intersection(label.insetBy(dx: -gap, dy: -gap))
    #expect(shared.isNull || shared.width * shared.height == 0)
  }

  @Test("A plate keeps off another mark's glyph its own mark sits inside")
  func otherGlyph() throws {
    // A decision's dot drawn inside a fill's arrow, a little off its centre: the decision's plate
    // must not cover the arrow.
    let arrow = CGRect(x: 92, y: 142, width: 16, height: 16)
    let centres = place([.init(id: 0, anchor: CGPoint(x: 103, y: 150), size: size, side: .above)], glyphs: [arrow])
    let centre = try #require(centres[0])
    let plate = CGRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height)
    let shared = plate.intersection(arrow)
    #expect(shared.isNull || shared.width * shared.height == 0)
  }

  @Test("With no clear place, a plate covers a candle before another mark")
  func candleBeforeGlyph() throws {
    // Candles everywhere but the plate's nearest place, where another mark's glyph sits: the plate
    // takes a place over the candles and leaves the glyph in sight.
    let candles = [
      CGRect(x: 0, y: 0, width: 400, height: 130), CGRect(x: 0, y: 146, width: 400, height: 154),
      CGRect(x: 0, y: 130, width: 160, height: 16), CGRect(x: 240, y: 130, width: 160, height: 16),
    ]
    let glyph = CGRect(x: 190, y: 131, width: 16, height: 14)
    let centres = place([.init(id: 0, anchor: CGPoint(x: 200, y: 150), size: size, side: .above)],
      candles: candles, glyphs: [glyph])
    let centre = try #require(centres[0])
    let plate = CGRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height)
    let shared = plate.intersection(glyph.insetBy(dx: -gap, dy: -gap))
    #expect(shared.isNull || shared.width * shared.height == 0)
  }

  @Test("A plate keeps its own mark's offset where it has one, else the shared one")
  func ownOffset() throws {
    // A small dot's plate sits closer to its dot than an arrow's plate to its arrow.
    let small: CGFloat = 2
    let centres = place([
      .init(id: 0, anchor: CGPoint(x: 100, y: 150), size: size, side: .above, offset: small),
      .init(id: 1, anchor: CGPoint(x: 300, y: 150), size: size, side: .above),
    ])
    #expect(try #require(centres[0]).y == 150 - small - size.height / 2)
    #expect(try #require(centres[1]).y == 150 - offset - size.height / 2)
  }

  @Test("A later plate that would cover an earlier one takes the other side")
  func otherSide() throws {
    // An exit, then a decision one candle on at the same price: both want the space above.
    let centres = place([
      .init(id: 0, anchor: CGPoint(x: 100, y: 150), size: size, side: .above),
      .init(id: 1, anchor: CGPoint(x: 110, y: 150), size: size, side: .above),
    ])
    #expect(try #require(centres[1]).y > 150)
  }

  @Test("A plate with no free side is left out; plates far apart all stay")
  func leftOut() {
    // A plot just two plates high and too narrow for a plate beside the marks within reach: the
    // third plate on the same spot finds no free place.
    let low = CGRect(x: 0, y: 0, width: 200, height: 48)
    let crowded = MarkPlateLayout.place([
      .init(id: 0, anchor: CGPoint(x: 100, y: 24), size: size, side: .above),
      .init(id: 1, anchor: CGPoint(x: 100, y: 24), size: size, side: .below),
      .init(id: 2, anchor: CGPoint(x: 105, y: 24), size: size, side: .above),
    ], avoiding: .init(), in: low, offset: offset, gap: gap)
    #expect(Set(crowded.keys) == [0, 1])
    // An entry's plate below its mark and a decision's above it, 60 points apart in price:
    // nothing meets, so the decision keeps its label (the retest's lost "ENTER").
    let apart = place([
      .init(id: 0, anchor: CGPoint(x: 100, y: 100), size: size, side: .above),
      .init(id: 1, anchor: CGPoint(x: 120, y: 160), size: size, side: .above),
    ])
    #expect(Set(apart.keys) == [0, 1])
  }

  @Test("A fill's plate under its mark gives way to a stop-out's above a lower mark")
  func fillUnderStopOut() throws {
    // The exit is placed first, above its mark 20 points lower than the fill: the fill's plate
    // below its own mark would cover it, so it goes above.
    let centres = place([
      .init(id: 0, anchor: CGPoint(x: 140, y: 170), size: size, side: .above),
      .init(id: 1, anchor: CGPoint(x: 100, y: 150), size: size, side: .below),
    ])
    #expect(try #require(centres[1]).y < 150)
  }

  @Test("Plates stay inside the plot, and a mark off screen has none")
  func insidePlot() throws {
    let centres = place([
      .init(id: 0, anchor: CGPoint(x: 10, y: 5), size: size, side: .above),
      .init(id: 1, anchor: CGPoint(x: 500, y: 150), size: size, side: .above),
    ])
    let edge = try #require(centres[0])
    #expect(edge.x - size.width / 2 >= frame.minX)
    #expect(edge.y - size.height / 2 >= frame.minY)
    #expect(centres[1] == nil)
  }

  /// The plate drawn at `centre`, and whether it keeps `gap` from `rect`.
  private func plate(at centre: CGPoint) -> CGRect {
    CGRect(x: centre.x - size.width / 2, y: centre.y - size.height / 2, width: size.width, height: size.height)
  }

  private func clear(_ centre: CGPoint, of rect: CGRect) -> Bool {
    let shared = rect.insetBy(dx: -gap, dy: -gap).intersection(plate(at: centre))
    return shared.isNull || shared.width * shared.height == 0
  }

  /// The room between a mark and its plate's nearest point, in plate heights.
  private func reach(_ centre: CGPoint, from mark: CGPoint) -> CGFloat {
    let rect = plate(at: centre)
    let across = max(rect.minX - mark.x, 0, mark.x - rect.maxX)
    let along = max(rect.minY - mark.y, 0, mark.y - rect.maxY)
    return (across * across + along * along).squareRoot() / size.height
  }

  @Test("A plate moves off the candle under its mark to the nearest clear place, within reach")
  func offCandles() throws {
    let mark = CGPoint(x: 100, y: 150)
    for candle in [CGRect(x: 95, y: 120, width: 10, height: 80), CGRect(x: 95, y: 0, width: 10, height: 170)] {
      let centre = try #require(place([.init(id: 0, anchor: mark, size: size, side: .above)], candles: [candle])[0])
      #expect(clear(centre, of: candle))
      #expect(reach(centre, from: mark) <= MarkPlateLayout.reach)
    }
    // Candles filling the whole plot: the plate keeps its own side, over them.
    let full = CGRect(x: 0, y: 0, width: 400, height: 300)
    let over = place([.init(id: 0, anchor: mark, size: size, side: .above)], candles: [full])
    #expect(try #require(over[0]) == CGPoint(x: 100, y: 150 - offset - size.height / 2))
  }

  @Test("A mark's own glyph is not in its plate's way; another mark's is")
  func glyphs() throws {
    let mark = CGPoint(x: 100, y: 150)
    let own = CGRect(x: 92, y: 142, width: 16, height: 16)
    let alone = place([.init(id: 0, anchor: mark, size: size, side: .above)], glyphs: [own])
    #expect(try #require(alone[0]) == CGPoint(x: 100, y: 150 - offset - size.height / 2))
    let neighbour = CGRect(x: 112, y: 122, width: 16, height: 16)
    let moved = try #require(place([.init(id: 0, anchor: mark, size: size, side: .above)], glyphs: [own, neighbour])[0])
    #expect(clear(moved, of: neighbour))
    #expect(reach(moved, from: mark) <= MarkPlateLayout.reach)
  }

  @Test("Where candles fill the height, a plate goes beside its mark at its price, never far off")
  func besideMark() throws {
    // A tall candle from 20 to 280 under a fill's mark: no place above or below within reach
    // is clear, beside the mark covers least.
    let candle = CGRect(x: 95, y: 20, width: 10, height: 260)
    let centres = place([.init(id: 0, anchor: CGPoint(x: 100, y: 150), size: size, side: .below)], candles: [candle])
    let centre = try #require(centres[0])
    #expect(centre.y == 150)
    #expect(centre.x - size.width / 2 >= 100 + offset)
  }

  @Test("Where every candle fills the height, a plate covers one near its mark, never one far along the row")
  func amongTallCandles() throws {
    // A candle every 10 points from top to bottom, those far to the right a little lower: the least
    // covered places lie there.
    let candles = stride(from: CGFloat(0), to: 400, by: 10).map { x in
      CGRect(x: x, y: x < 180 ? 0 : 140, width: 6, height: 300)
    }
    let mark = CGPoint(x: 103, y: 150)
    let centre = try #require(place([.init(id: 0, anchor: mark, size: size, side: .above)], candles: candles)[0])
    #expect(reach(centre, from: mark) <= MarkPlateLayout.reach + candles[0].width / size.height)
  }

  @Test("A plate slides sideways off a candle beside its mark before moving further away")
  func slides() throws {
    // Candles to the left of the exit's mark, above and below it, cover both centred places.
    let candle = CGRect(x: 60, y: 100, width: 38, height: 60)
    let lower = CGRect(x: 60, y: 175, width: 38, height: 60)
    let centres = place(
      [.init(id: 0, anchor: CGPoint(x: 100, y: 170), size: size, side: .above)], candles: [candle, lower])
    let centre = try #require(centres[0])
    #expect(centre.y < 170)
    #expect(centre.x - size.width / 2 >= candle.maxX + gap)
  }

  @Test("In a cluster, a plate with few clear places is not crowded onto a candle by an earlier one")
  func cluster() throws {
    // A fill's plate below its mark and the next mark's above, 10 points apart, between two
    // candles: in priority order the first takes the second's one clear place (KXTR).
    let candles = [CGRect(x: 220, y: 150, width: 10, height: 40), CGRect(x: 290, y: 130, width: 10, height: 70)]
    let centres = place([
      .init(id: 0, anchor: CGPoint(x: 270, y: 150), size: size, side: .below),
      .init(id: 1, anchor: CGPoint(x: 270, y: 160), size: size, side: .above),
    ], candles: candles)
    #expect(Set(centres.keys) == [0, 1])
    for centre in centres.values {
      #expect(candles.allSatisfy { clear(centre, of: $0) })
    }
  }

  @Test("A cluster on a tall candle stacks its plates clear of it, as measured on the iPad")
  func tallCandleCluster() throws {
    // KXTR on the iPad in landscape, 2026-11-27, measured from the screenshot in points: an exit
    // on the tall 10:00 candle, and a fill, an entry decision and a watch at one price on the
    // 09:35 and 09:40 candles. The only clear places lie past the tall candle.
    let line: CGFloat = 13.5
    let plot = CGRect(x: 261, y: 406.75, width: 609, height: 232.25)
    let span = { (left: CGFloat, right: CGFloat, top: CGFloat, bottom: CGFloat) in
      CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
    let candles = [
      span(262.35, 267.48, 531.75, 577.5), span(270.03, 275.17, 476, 535.75), span(277.87, 282.99, 422.5, 483),
      span(285.59, 290.71, 420.5, 428), span(293.35, 298.47, 420.5, 429), span(301.11, 306.22, 421, 429.25),
      span(308.9, 314, 421.25, 620.25), span(316.62, 321.74, 613, 621.5), span(326.4, 327.4, 613, 620.5),
      span(332.13, 337.25, 612.5, 620.5), span(339.95, 344.73, 613, 619.5),
    ]
    let marks = [
      CGPoint(x: 308.75, y: 553), CGPoint(x: 276.5, y: 479.5), CGPoint(x: 274.75, y: 479.75),
      CGPoint(x: 272.75, y: 479.75),
    ]
    let glyphs = marks.map { CGRect(x: $0.x - line / 2, y: $0.y - line / 2, width: line, height: line) }
    let widths: [CGFloat] = [90, 103.5, 42, 42]
    let sides: [MarkPlateLayout.Side] = [.above, .below, .above, .above]
    let items = marks.indices.map { index in
      MarkPlateLayout.Item(
        id: index, anchor: marks[index], size: CGSize(width: widths[index], height: 17.5), side: sides[index])
    }
    let centres = MarkPlateLayout.place(
      items, avoiding: .init(candles: candles, glyphs: glyphs), in: plot, offset: line / 2 + gap, gap: gap)
    #expect(Set(centres.keys) == Set(marks.indices))
    for item in items {
      let centre = try #require(centres[item.id])
      let rect = CGRect(
        x: centre.x - item.size.width / 2, y: centre.y - item.size.height / 2,
        width: item.size.width, height: item.size.height)
      #expect(candles.allSatisfy { candle in
        let shared = candle.insetBy(dx: -gap, dy: -gap).intersection(rect)
        return shared.isNull || shared.width * shared.height == 0
      })
    }
  }

  @Test("A price line's label starts after the marks it would hide, and stays where the plot ends first")
  func lineLabelPastMarks() {
    let frame = CGRect(x: 0, y: 0, width: 200, height: 100)
    let label = CGRect(x: 0, y: 40, width: 80, height: 16)
    let near = CGRect(x: 10, y: 40, width: 16, height: 16), next = CGRect(x: 60, y: 44, width: 16, height: 16)
    let above = CGRect(x: 10, y: 0, width: 16, height: 16)
    #expect(MarkPlateLayout.moved(label, past: [above], in: frame, gap: 2) == label)
    #expect(MarkPlateLayout.moved(label, past: [near], in: frame, gap: 2).minX == 28)
    #expect(MarkPlateLayout.moved(label, past: [near, next], in: frame, gap: 2).minX == 78)
    let last = CGRect(x: 130, y: 40, width: 16, height: 16)
    #expect(MarkPlateLayout.moved(label, past: [near, next, last], in: frame, gap: 2) == label)
  }

  @Test("A price line's label moved past a mark keeps its gap to a button or a price, or does not move")
  func lineLabelPastMarksClear() {
    let frame = CGRect(x: 0, y: 0, width: 200, height: 100)
    let label = CGRect(x: 0, y: 40, width: 80, height: 16)
    let mark = CGRect(x: 10, y: 40, width: 16, height: 16)
    let moved = label.offsetBy(dx: 28, dy: 0)
    func placed(clearOf left: CGFloat, y: CGFloat = 40) -> CGRect {
      let kept = CGRect(x: left, y: y, width: 30, height: 16)
      return MarkPlateLayout.moved(label, past: [mark], clearOf: [kept], in: frame, gap: 2)
    }
    #expect(placed(clearOf: 100) == label)
    #expect(placed(clearOf: 109) == label)
    #expect(placed(clearOf: 110) == moved)
    #expect(placed(clearOf: 100, y: 0) == moved)
  }

  @Test("A mark's plate goes around the label of the line that begins at its mark")
  func lineLabelKept() throws {
    let start = CGPoint(x: 100, y: 150)
    let label = try #require(MarkPlateLayout.lineLabels([.init(line: start.y, start: start.x, size: size)], in: frame)[0])
    #expect(label == CGRect(x: start.x, y: start.y - size.height, width: size.width, height: size.height))
    let centre = try #require(MarkPlateLayout.place(
      [.init(id: 0, anchor: start, size: size, side: .above)], avoiding: .init(), in: frame, offset: offset, gap: gap,
      reserved: [label])[0])
    #expect(clear(centre, of: label))
  }

  @Test("Lines a few cents apart keep their labels apart, inside the plot")
  func lineLabelsApart() throws {
    let labels = MarkPlateLayout.lineLabels([
      .init(line: 150, start: 380, size: size), .init(line: 153, start: 380, size: size),
      .init(line: nil, start: 380, size: size),
    ], in: frame)
    let entry = try #require(labels[0])
    let stop = try #require(labels[1])
    #expect(!entry.insetBy(dx: gap / 2, dy: gap / 2).intersects(stop.insetBy(dx: gap / 2, dy: gap / 2)))
    #expect(frame.contains(entry) && frame.contains(stop))
    #expect(labels[2] == nil)
  }

  @Test("A line without a beginning has its label at the plot's left edge, centred on it")
  func lineLabelAtTheEdge() throws {
    let label = try #require(MarkPlateLayout.lineLabels([.init(line: 150, start: nil, size: size)], in: frame)[0])
    #expect(label == CGRect(x: frame.minX, y: 150 - size.height / 2, width: size.width, height: size.height))
  }

  @Test("A line that begins past the plot's right end has no label, and leaves its room to the others")
  func lineLabelNotOnScreen() throws {
    let labels = MarkPlateLayout.lineLabels([
      .init(line: 150, start: frame.maxX, size: size), .init(line: 150, start: frame.maxX + size.width, size: size),
      .init(line: 150, start: 100, size: size),
    ], in: frame)
    #expect(labels[0] == nil && labels[1] == nil)
    #expect(labels[2] == CGRect(x: 100, y: 150 - size.height, width: size.width, height: size.height))
  }

  @Test("A label stays inside the plot when its line begins before the left end or close to the right one")
  func lineLabelInsideThePlot() throws {
    let labels = MarkPlateLayout.lineLabels([
      .init(line: 100, start: frame.minX - size.width, size: size),
      .init(line: 200, start: frame.maxX - size.width / 2, size: size),
    ], in: frame)
    #expect(try #require(labels[0]).minX == frame.minX)
    #expect(try #require(labels[1]).maxX == frame.maxX)
  }

  @Test("A label that would run under the button over the plot ends before it; one clear of it stays")
  func lineLabelBesideTheButton() throws {
    let button = CGRect(x: 360, y: 260, width: 30, height: 30)
    let labels = MarkPlateLayout.lineLabels([
      .init(line: 280, start: 320, size: size), .init(line: 100, start: 320, size: size),
    ], in: frame, before: button, gap: gap)
    #expect(try #require(labels[0]).maxX == button.minX - gap)
    #expect(try #require(labels[1]).maxX == frame.maxX)
  }
}
