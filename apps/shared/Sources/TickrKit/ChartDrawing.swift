import CoreGraphics
import Foundation

/// A shape a person drew over the candles. Its ends are kept as time and price, so it stays on its
/// candles at any zoom and candle length.
public struct ChartDrawing: Codable, Hashable, Identifiable, Sendable {
  public enum Kind: String, KnownDecodable, Codable, CaseIterable, Sendable {
    case trend, level, ray, channel, area, fibonacci
  }

  /// The colour, by its place in the design's list of drawing colours.
  public enum Ink: String, KnownDecodable, Codable, CaseIterable, Sendable {
    case cyan, amber, violet, orange, blue
  }

  public struct Anchor: Codable, Hashable, Sendable {
    public var time: Date
    public var price: Double

    public init(time: Date, price: Double) {
      self.time = time
      self.price = price
    }
  }

  public let id: UUID
  public let kind: Kind
  public var ink: Ink
  public var start: Anchor
  public var end: Anchor
  /// How far under its first line a channel's second one runs, in price; 0 for the other kinds.
  public var width: Double

  public init(kind: Kind, ink: Ink, start: Anchor, end: Anchor, width: Double = 0, id: UUID = UUID()) {
    self.id = id
    self.kind = kind
    self.ink = ink
    self.start = start
    self.end = end
    self.width = width
  }

  /// The retracements of a Fibonacci drawing, as shares of the way back from its end to its start.
  public static let retracements = [0, 0.236, 0.382, 0.5, 0.618, 0.786, 1]

  /// The price of a retracement.
  public func price(at share: Double) -> Double { end.price + (start.price - end.price) * share }
}

/// Where the candles stand on the screen: turns a drawing's times and prices into points and back.
/// Every candle takes the same width (the chart has no gaps).
public struct ChartPlane: Equatable, Sendable {
  let candles: [Candle]
  let clock: GaplessClock
  /// Middle of the first candle, and the width of one, in points.
  let origin: Double
  let step: Double
  /// The prices at the plot's top and bottom edge, and its size in points.
  let top: Double
  let bottom: Double
  public let size: CGSize

  /// `candles` with their real times, oldest first; nil without one or without room.
  public init?(candles: [Candle], origin: Double, step: Double, prices: ClosedRange<Double>, size: CGSize) {
    guard !candles.isEmpty, step > 0, size.width > 0, size.height > 0, prices.upperBound > prices.lowerBound
    else { return nil }
    self.candles = candles
    clock = GaplessClock(candles: candles, length: step)
    self.origin = origin
    self.step = step
    top = prices.upperBound
    bottom = prices.lowerBound
    self.size = size
  }

  public func y(_ price: Double) -> Double { (top - price) / (top - bottom) * size.height }
  public func price(_ y: Double) -> Double { top - y / size.height * (top - bottom) }

  /// The candle `time` falls in (after a minute without trades, the one before); nil when the chart
  /// does not hold that time, where a place would be a guess.
  func index(_ time: Date) -> Int? {
    guard let last = candles.last, time < last.end else { return nil }
    return clock.index(atOrBefore: time)
  }

  /// The candle under or nearest to `x`.
  func index(x: Double) -> Int {
    Int(min(max(((x - origin) / step).rounded(), 0), Double(candles.count - 1)))
  }

  public func point(_ anchor: ChartDrawing.Anchor) -> CGPoint? {
    index(anchor.time).map { CGPoint(x: origin + Double($0) * step, y: y(anchor.price)) }
  }

  /// How near a candle's open, high, low or close the finger must be to land on it, in points.
  public static let magnet = 12.0

  /// The anchor under `point`: on its candle, at the nearest of that candle's prices within
  /// `magnet`, else at the finger's own.
  public func anchor(_ point: CGPoint) -> ChartDrawing.Anchor {
    let candle = candles[index(x: point.x)]
    let near = [candle.high, candle.low, candle.open, candle.close]
      .map { (price: $0, away: abs(y($0) - point.y)) }
      .filter { $0.away < Self.magnet }
      .min { $0.away < $1.away }
    return ChartDrawing.Anchor(time: candle.start, price: near?.price ?? price(point.y))
  }

  /// The anchor under `point` for an end that stood at `old`: while it stays on that candle it
  /// keeps its time, which is finer than a longer candle's start.
  func anchor(_ point: CGPoint, from old: ChartDrawing.Anchor) -> ChartDrawing.Anchor {
    var anchor = anchor(point)
    if index(anchor.time) == index(old.time) { anchor.time = old.time }
    return anchor
  }

  /// `drawing` moved by a price and by whole candles, as many of `count` as both its ends have
  /// room for, so it is never bent; nil when it has no place on the chart.
  func moved(_ drawing: ChartDrawing, candles count: Int, price: Double) -> ChartDrawing? {
    guard let start = index(drawing.start.time), let end = index(drawing.end.time) else { return nil }
    let count = min(max(count, -min(start, end)), candles.count - 1 - max(start, end))
    var drawing = drawing
    drawing.start = ChartDrawing.Anchor(
      time: time(drawing.start.time, on: start, movedTo: start + count), price: drawing.start.price + price)
    drawing.end = ChartDrawing.Anchor(
      time: time(drawing.end.time, on: end, movedTo: end + count), price: drawing.end.price + price)
    return drawing
  }

  /// `time` of one candle carried to another, as far into it, so a drawing moved on long candles
  /// keeps its shape on short ones.
  private func time(_ time: Date, on index: Int, movedTo target: Int) -> Date {
    guard target != index else { return time }
    let last = candles[target].end.timeIntervalSinceReferenceDate.nextDown
    return min(candles[target].start + time.timeIntervalSince(candles[index].start),
      Date(timeIntervalSinceReferenceDate: last))
  }
}

/// The parts of a drawing a finger can take.
public enum DrawingPart: Hashable, Sendable {
  case start, end, width, whole
}

public extension ChartPlane {
  /// Reach of a drawing's handle and of its line, in points.
  static let handleReach = 20.0
  static let lineReach = 14.0

  /// The points a drawing shows handles at while it is selected; empty when its place is not on
  /// the chart.
  func handles(_ drawing: ChartDrawing) -> [(part: DrawingPart, point: CGPoint)] {
    if drawing.kind == .level { return [(.whole, CGPoint(x: size.width / 2, y: y(drawing.start.price)))] }
    guard let start = point(drawing.start), let end = point(drawing.end) else { return [] }
    var handles: [(part: DrawingPart, point: CGPoint)] = [(.start, start), (.end, end)]
    if drawing.kind == .channel {
      let middle = (drawing.start.price + drawing.end.price) / 2 - drawing.width
      handles.append((.width, CGPoint(x: (start.x + end.x) / 2, y: y(middle))))
    }
    return handles
  }

  /// The straight lines a drawing consists of; an area has none, only its box.
  func lines(_ drawing: ChartDrawing) -> [(from: CGPoint, to: CGPoint)] {
    if drawing.kind == .level {
      let height = y(drawing.start.price)
      return [(CGPoint(x: 0, y: height), CGPoint(x: size.width, y: height))]
    }
    guard let start = point(drawing.start), let end = point(drawing.end) else { return [] }
    switch drawing.kind {
    case .level, .area: return []
    case .trend: return [(start, end)]
    case .ray: return [(start, edge(from: start, through: end))]
    case .channel:
      let drop = y(drawing.start.price - drawing.width) - start.y
      return [(start, end), (CGPoint(x: start.x, y: start.y + drop), CGPoint(x: end.x, y: end.y + drop))]
    case .fibonacci:
      return ChartDrawing.retracements.map { share in
        let height = y(drawing.price(at: share))
        return (CGPoint(x: min(start.x, end.x), y: height), CGPoint(x: max(start.x, end.x), y: height))
      }
    }
  }

  /// The box between a drawing's two ends; nil when its place is not on the chart.
  func box(_ drawing: ChartDrawing) -> CGRect? {
    guard let start = point(drawing.start), let end = point(drawing.end) else { return nil }
    return CGRect(
      x: min(start.x, end.x), y: min(start.y, end.y), width: abs(end.x - start.x), height: abs(end.y - start.y))
  }

  /// Where a touch takes `drawing`: on and near its handles and lines, and inside an area or a
  /// Fibonacci. A channel's inside is not its own: a touch there scrolls the chart.
  func reach(of drawing: ChartDrawing) -> CGPath {
    var reach: CGPath = CGMutablePath()
    for (from, to) in lines(drawing) {
      let line = CGMutablePath()
      line.move(to: from)
      line.addLine(to: to)
      reach = reach.union(line.copy(
        strokingWithWidth: Self.lineReach + Self.lineReach, lineCap: .round, lineJoin: .round, miterLimit: 0))
    }
    for (_, point) in ends(drawing) {
      reach = reach.union(CGPath(ellipseIn: CGRect(origin: point, size: .zero)
        .insetBy(dx: -Self.handleReach, dy: -Self.handleReach), transform: nil))
    }
    if drawing.kind == .area || drawing.kind == .fibonacci, let box = box(drawing) {
      reach = reach.union(CGPath(rect: box, transform: nil))
    }
    return reach
  }

  /// The part of `drawing` under `point`: the nearest handle in reach, else the whole of it.
  func part(of drawing: ChartDrawing, at point: CGPoint) -> DrawingPart? {
    guard reach(of: drawing).contains(point) else { return nil }
    let handle = ends(drawing)
      .map { (part: $0.part, away: Self.distance($0.point, point)) }
      .filter { $0.away < Self.handleReach }
      .min { $0.away < $1.away }
    return handle?.part ?? .whole
  }

  /// The handles that move a part of a drawing; a level's only moves it whole, as its line does.
  private func ends(_ drawing: ChartDrawing) -> [(part: DrawingPart, point: CGPoint)] {
    handles(drawing).filter { $0.part != .whole }
  }

  /// Where the line from `start` through `end` leaves the plot's side; `end` itself while the two
  /// are one point, which has no direction.
  private func edge(from start: CGPoint, through end: CGPoint) -> CGPoint {
    guard end != start else { return end }
    guard end.x != start.x else { return CGPoint(x: end.x, y: end.y < start.y ? 0 : size.height) }
    let side = end.x > start.x ? max(size.width, end.x) : min(0, end.x)
    return CGPoint(x: side, y: start.y + (end.y - start.y) / (end.x - start.x) * (side - start.x))
  }

  static func distance(_ one: CGPoint, _ other: CGPoint) -> Double {
    let across = one.x - other.x, down = one.y - other.y
    return (across * across + down * down).squareRoot()
  }
}
