import SwiftUI

/// The part of SVG path data the design's glyphs use: moves, lines (also horizontal and vertical),
/// cubic curves, elliptical arcs without rotation and close, absolute (upper case) or relative
/// (lower case).
enum SVGPath {
  /// Line segments that stand in for a quarter turn of an arc.
  static let segmentsPerQuarter: CGFloat = 6
  /// A whole turn, in radians.
  static let fullTurn = CGFloat.pi * 2

  /// The commands read, by their upper-case letter.
  enum Command: Character {
    case move = "M", line = "L", horizontal = "H", vertical = "V", cubic = "C", arc = "A", close = "Z"
  }

  static func parse(_ data: String) -> Path {
    var path = Path()
    var tokens = Tokenizer(data)
    var current = CGPoint.zero
    var start = CGPoint.zero
    var command = Command.move
    var relative = false
    while let next = tokens.command() ?? (tokens.hasNumber ? (command, relative) : nil) {
      (command, relative) = next
      let base = relative ? current : .zero
      switch command {
      case .close:
        path.closeSubpath()
        current = start
      case .cubic:
        guard let first = tokens.point(base), let second = tokens.point(base), let end = tokens.point(base)
        else { return path }
        path.addCurve(to: end, control1: first, control2: second)
        current = end
      case .arc:
        guard let arc = tokens.arc(base) else { return path }
        addArc(to: &path, from: current, arc)
        current = arc.end
      case .move, .line, .horizontal, .vertical:
        guard let point = tokens.target(command, base: base, current: current) else { return path }
        if command == .move {
          path.move(to: point)
          start = point
          // Further pairs after a move are lines.
          command = .line
        } else {
          path.addLine(to: point)
        }
        current = point
      }
    }
    return path
  }

  /// An arc command's end point, radii and flags (no rotation: the glyphs use none).
  struct Arc {
    let end: CGPoint
    let radius: CGSize
    let large: Bool
    let sweep: Bool
  }

  /// An arc without rotation, as line segments: the endpoint form of the SVG spec turned into its
  /// centre form (SVG 1.1, appendix F.6.5).
  private static func addArc(to path: inout Path, from: CGPoint, _ arc: Arc) {
    let to = arc.end
    let large = arc.large
    let sweep = arc.sweep
    var rx = abs(arc.radius.width)
    var ry = abs(arc.radius.height)
    guard rx > 0, ry > 0, from != to else {
      path.addLine(to: to)
      return
    }
    let mid = CGPoint(x: (from.x - to.x) / 2, y: (from.y - to.y) / 2)
    // Radii too small for the chord grow until they reach it.
    let lambda = (mid.x * mid.x) / (rx * rx) + (mid.y * mid.y) / (ry * ry)
    if lambda > 1 {
      rx *= lambda.squareRoot()
      ry *= lambda.squareRoot()
    }
    let numerator = max(0, rx * rx * ry * ry - rx * rx * mid.y * mid.y - ry * ry * mid.x * mid.x)
    let denominator = rx * rx * mid.y * mid.y + ry * ry * mid.x * mid.x
    let factor = (large == sweep ? -1 : 1) * (numerator / denominator).squareRoot()
    let offset = CGPoint(x: factor * rx * mid.y / ry, y: -factor * ry * mid.x / rx)
    let centre = CGPoint(x: offset.x + (from.x + to.x) / 2, y: offset.y + (from.y + to.y) / 2)
    let startAngle = atan2((mid.y - offset.y) / ry, (mid.x - offset.x) / rx)
    let endAngle = atan2((-mid.y - offset.y) / ry, (-mid.x - offset.x) / rx)
    var delta = endAngle - startAngle
    if sweep, delta < 0 { delta += fullTurn }
    if !sweep, delta > 0 { delta -= fullTurn }
    let quarters = abs(delta) / (CGFloat.pi / 2)
    let count = max(1, Int((quarters * segmentsPerQuarter).rounded(.up)))
    for index in 1...count {
      let angle = startAngle + delta * CGFloat(index) / CGFloat(count)
      path.addLine(to: CGPoint(x: centre.x + rx * cos(angle), y: centre.y + ry * sin(angle)))
    }
  }

  /// Reads commands and numbers off SVG path data.
  private struct Tokenizer {
    private let characters: [Character]
    private var index = 0

    init(_ data: String) {
      characters = Array(data)
    }

    private mutating func skipSeparators() {
      while index < characters.count, characters[index] == " " || characters[index] == "," { index += 1 }
    }

    /// The next command and whether it is relative (lower case), consumed; nil when numbers
    /// follow instead or the letter is not one this reader knows.
    mutating func command() -> (Command, Bool)? {
      skipSeparators()
      guard index < characters.count, let upper = characters[index].uppercased().first,
        let command = Command(rawValue: upper) else { return nil }
      defer { index += 1 }
      return (command, characters[index].isLowercase)
    }

    var hasNumber: Bool {
      var probe = self
      probe.skipSeparators()
      guard probe.index < probe.characters.count else { return false }
      let character = probe.characters[probe.index]
      return character.isNumber || character == "-" || character == "+" || character == "."
    }

    /// The next number: an optional sign, digits and at most one decimal point (".7", "-.7").
    mutating func number() -> CGFloat? {
      skipSeparators()
      let first = index
      if index < characters.count, characters[index] == "-" || characters[index] == "+" { index += 1 }
      var seenPoint = false
      while index < characters.count {
        let character = characters[index]
        if character.isNumber {
          index += 1
        } else if character == ".", !seenPoint {
          seenPoint = true
          index += 1
        } else {
          break
        }
      }
      return Double(String(characters[first..<index])).map { CGFloat($0) }
    }

    /// Where a move, line, horizontal or vertical command goes.
    mutating func target(_ command: Command, base: CGPoint, current: CGPoint) -> CGPoint? {
      switch command {
      case .horizontal: return number().map { CGPoint(x: $0 + base.x, y: current.y) }
      case .vertical: return number().map { CGPoint(x: current.x, y: $0 + base.y) }
      default: return point(base)
      }
    }

    /// An arc's numbers: radii, rotation (ignored), the large-arc and sweep flags, the end point.
    mutating func arc(_ base: CGPoint) -> Arc? {
      guard let rx = number(), let ry = number(), number() != nil, let large = number(), let sweep = number(),
        let end = point(base) else { return nil }
      return Arc(end: end, radius: CGSize(width: rx, height: ry), large: large != 0, sweep: sweep != 0)
    }

    mutating func point(_ base: CGPoint) -> CGPoint? {
      guard let x = number(), let y = number() else { return nil }
      return CGPoint(x: x + base.x, y: y + base.y)
    }
  }
}
