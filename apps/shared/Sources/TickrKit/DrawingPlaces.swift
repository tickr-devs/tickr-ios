import CoreGraphics

/// Where the words of the drawings stand, so that none is cut off or covers another.
public extension ChartPlane {
  /// How much nearer than a whole tag two tags may come through rounding, in points.
  private static let tagRounding = 0.5
  /// The order in which a Fibonacci's retracements get room for their words, by their places in
  /// `ChartDrawing.retracements`: both ends, the middle, then outwards from it.
  private static let namedFirst = [0, 6, 3, 4, 2, 5, 1]

  /// The middles of the levels' tags on the scale, for levels at `prices`: each at its level, else at
  /// the nearest place a whole tag (`height`) away from the tags at `taken` and from the levels'
  /// tags before it. Nil for a level off the scale, where no place is left, and for a tag that would
  /// cover the `touched` candle's one, which comes and goes: the levels' tags do not move for it.
  func tagPlaces(
    _ prices: [Double], clearOf taken: [Double], touched: Double? = nil, height: Double
  ) -> [Double?] {
    let first = height / 2, last = size.height - height / 2
    guard first <= last else { return prices.map { _ in nil } }
    var taken = taken
    return prices.map { price in
      let level = y(price)
      guard (0...size.height).contains(level) else { return nil }
      var places = [level]
      for tag in taken { places += [tag - height, tag + height] }
      let inside = places.map { place in min(max(place, first), last) }
      let least = height - Self.tagRounding
      let free = inside.filter { place in taken.allSatisfy { tag in abs(tag - place) > least } }
      let nearest = free.min { one, other in abs(one - level) < abs(other - level) }
      guard let nearest else { return nil }
      taken.append(nearest)
      if let touched, abs(touched - nearest) <= least { return nil }
      return nearest
    }
  }

  /// Where the words of a Fibonacci's `lines` stand, `words` being their sizes: over the line's part
  /// on screen, under it at the plot's top, and moved left at its right edge. Nil for a line off the
  /// plot, and for words that would cover those of a line named before it.
  func namePlaces(_ lines: [(from: CGPoint, to: CGPoint)], words: [CGSize], margin: Double) -> [CGRect?] {
    var places = [CGRect?](repeating: nil, count: lines.count)
    for index in Self.namedFirst where lines.indices.contains(index) && words.indices.contains(index) {
      guard let place = namePlace(lines[index], words[index], margin: margin),
        !places.contains(where: { $0?.intersects(place) == true }) else { continue }
      places[index] = place
    }
    return places
  }

  private func namePlace(_ line: (from: CGPoint, to: CGPoint), _ words: CGSize, margin: Double) -> CGRect? {
    guard line.to.x > 0, line.from.x < size.width, (0...size.height).contains(line.from.y),
      words.width <= size.width else { return nil }
    let left = min(max(line.from.x, 0) + margin, size.width - words.width)
    let top = line.from.y >= words.height ? line.from.y - words.height : line.from.y
    guard top + words.height <= size.height else { return nil }
    return CGRect(origin: CGPoint(x: left, y: top), size: words)
  }
}
