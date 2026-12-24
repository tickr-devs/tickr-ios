import Charts
import SwiftUI
import TickrDesign
import TickrKit

/// The price pane's trade and decision plates, drawn over the chart where `MarkPlateLayout` puts
/// them (none covers another), instead of each mark's own annotation, which Swift Charts places
/// without regard for its neighbours. The Mac and iPad chart and the iPhone chart draw them.
public struct ChartMarkPlates: View {
  public struct Plate {
    let time: Date
    let price: Double
    let label: LocalizedStringResource
    let color: Color
    let textColor: Color
    let side: MarkPlateLayout.Side
    /// How far its mark's glyph is drawn above its price, in points (a mark moved clear of
    /// another, `ChartMarkerLayout`): the plate goes around the glyph where it is drawn.
    let lift: CGFloat
    /// Its mark's glyph's side, in points; nil for the view's `glyphSide`.
    let glyphSide: CGFloat?

    public init(
      time: Date, price: Double, label: LocalizedStringResource, color: Color, textColor: Color,
      side: MarkPlateLayout.Side, lift: CGFloat = 0, glyphSide: CGFloat? = nil
    ) {
      self.time = time
      self.price = price
      self.label = label
      self.color = color
      self.textColor = textColor
      self.side = side
      self.lift = lift
      self.glyphSide = glyphSide
    }
  }

  /// A mark's glyph: at its time and price, drawn `lift` points above that price, `side` points
  /// across (nil for the view's `glyphSide`).
  public struct Glyph {
    let time: Date
    let price: Double
    let lift: CGFloat
    let side: CGFloat?

    public init(time: Date, price: Double, lift: CGFloat = 0, side: CGFloat? = nil) {
      self.time = time
      self.price = price
      self.lift = lift
      self.side = side
    }
  }

  /// A label the chart draws itself beside a point (a high's or low's price with its leader):
  /// its text in the plates' regular font plus `extra` points, before (`leading`) or
  /// after the point, kept inside the plot. The plates go around it.
  public struct Spot {
    let time: Date
    let price: Double
    let text: String
    let extra: CGFloat
    let leading: Bool

    public init(time: Date, price: Double, text: String, extra: CGFloat, leading: Bool) {
      self.time = time
      self.price = price
      self.text = text
      self.extra = extra
      self.leading = leading
    }
  }

  /// A price line's label ("POS 31 @ 31.19"), drawn where its line begins on screen (`start`; nil
  /// for a line across the whole plot) at its price, or just `above` the line, kept inside the
  /// plot; the marks' plates go around it.
  public struct Level {
    let price: Double
    let label: LocalizedStringResource
    let color: Color
    let textColor: Color
    let start: Date?
    let above: Bool

    public init(
      price: Double, label: LocalizedStringResource, color: Color, textColor: Color, start: Date? = nil,
      above: Bool = false
    ) {
      self.price = price
      self.label = label
      self.color = color
      self.textColor = textColor
      self.start = start
      self.above = above
    }
  }

  /// A candle's reach on the chart, wick to wick, across its body.
  public struct Column {
    let start: Date
    let end: Date
    let low: Double
    let high: Double

    public init(start: Date, end: Date, low: Double, high: Double) {
      self.start = start
      self.end = end
      self.low = low
      self.high = high
    }
  }

  /// In priority order: the first keeps its place when two would meet.
  let plates: [Plate]
  /// What the plates keep clear of where they can: the candles drawn, and every mark's glyph.
  let columns: [Column]
  let glyphs: [Glyph]
  /// The price lines' labels, placed before the plates, in priority order: a plot too short for
  /// all of them leaves out the last ones (`PriceTagPlacement`).
  let levels: [Level]
  /// Labels drawn by the chart itself, kept clear like the levels.
  let spots: [Spot]
  let proxy: ChartProxy
  /// A mark glyph's side, in points; nil for the glyph drawn at the plate's text size (the Mac
  /// chart's marks).
  let glyphSide: CGFloat?
  /// The text size the plates are drawn at: a chart caps it below the system's setting, and the
  /// plates are measured at the size they are drawn at.
  @Environment(\.dynamicTypeSize) private var typeSize

  public init(
    plates: [Plate], columns: [Column], glyphs: [Glyph], levels: [Level] = [], spots: [Spot] = [],
    proxy: ChartProxy, glyphSide: CGFloat? = nil
  ) {
    self.plates = plates
    self.columns = columns
    self.glyphs = glyphs
    self.levels = levels
    self.spots = spots
    self.proxy = proxy
    self.glyphSide = glyphSide
  }

  public var body: some View {
    GeometryReader { geometry in
      if let plotFrame = proxy.plotFrame {
        let plot = geometry[plotFrame]
        // The part of the plot on screen: the price pane's plot is as wide as the whole day.
        let frame = plot.intersection(CGRect(origin: .zero, size: geometry.size))
        if !frame.isNull {
          let lines = levelRects(origin: plot.origin, in: frame)
          ForEach(levels.indices, id: \.self) { index in
            if let rect = lines[index] {
              let level = levels[index]
              ChartMarkPlate(level.label, color: level.color, textColor: level.textColor)
                .position(x: rect.midX, y: rect.midY)
            }
          }
          let centres = MarkPlateLayout.place(
            items(origin: plot.origin),
            avoiding: .init(candles: candleRects(origin: plot.origin), glyphs: glyphRects(origin: plot.origin)),
            in: frame, offset: markOffset(glyphSide), gap: Tokens.Space.xxs,
            reserved: lines.compactMap { $0 } + spotRects(origin: plot.origin, in: frame))
          ForEach(plates.indices, id: \.self) { index in
            if let centre = centres[index] {
              let plate = plates[index]
              ChartMarkPlate(plate.label, color: plate.color, textColor: plate.textColor)
                .position(centre)
            }
          }
        }
      }
    }
    .allowsHitTesting(false)
  }

  private func items(origin: CGPoint) -> [MarkPlateLayout.Item] {
    plates.indices.compactMap { index in
      let plate = plates[index]
      guard let point = proxy.position(for: (x: plate.time, y: plate.price)) else { return nil }
      return MarkPlateLayout.Item(
        id: index, anchor: CGPoint(x: origin.x + point.x, y: origin.y + point.y - plate.lift),
        size: size(plate.label), side: plate.side, offset: plate.glyphSide.map(markOffset))
    }
  }

  /// Each level's label where its line begins in `frame`, or right after a mark it would hide there,
  /// centred on its price or above it, kept inside `frame` and clear of the other levels' labels (an
  /// entry and its stop a few cents apart); nil for a price off the scale, for a line that begins
  /// past `frame`, and for the last levels where the plot is too short for all.
  private func levelRects(origin: CGPoint, in frame: CGRect) -> [CGRect?] {
    let sizes = levels.map { size($0.label) }
    let starts = levels.map { level -> CGFloat? in
      guard let start = level.start else { return frame.minX }
      return proxy.position(forX: start).map { max(origin.x + $0, frame.minX) }.flatMap { $0 < frame.maxX ? $0 : nil }
    }
    let centres = levels.indices.map { index -> CGFloat? in
      guard starts[index] != nil, let y = proxy.position(forY: levels[index].price) else { return nil }
      return origin.y + y - (levels[index].above ? sizes[index].height / 2 + Tokens.Space.xxs : 0)
    }
    let drawn = levels.indices.filter { centres[$0] != nil }
    let half = Double(drawn.map { sizes[$0].height }.max() ?? 0) / 2
    let placed = PriceTagPlacement.positions(of: drawn.map { Double(centres[$0] ?? 0) },
      in: Double(frame.minY)...Double(frame.maxY), halfHeight: half)
    let marks = glyphRects(origin: origin)
    var rects = [CGRect?](repeating: nil, count: levels.count)
    for (index, middle) in zip(drawn, placed) {
      guard let middle, let start = starts[index] else { continue }
      let left = max(min(start, frame.maxX - sizes[index].width), frame.minX)
      let label = CGRect(x: left, y: CGFloat(middle) - sizes[index].height / 2,
        width: sizes[index].width, height: sizes[index].height)
      // The position's own entry mark stands on its line: the label starts after it.
      rects[index] = MarkPlateLayout.moved(label, past: marks, in: frame, gap: Tokens.Space.xxs)
    }
    return rects
  }

  private func candleRects(origin: CGPoint) -> [CGRect] {
    columns.compactMap { column -> CGRect? in
      guard let left = proxy.position(forX: column.start), let right = proxy.position(forX: column.end),
        let top = proxy.position(forY: column.high), let bottom = proxy.position(forY: column.low)
      else { return nil }
      return CGRect(x: origin.x + left, y: origin.y + top, width: right - left, height: bottom - top)
    }
  }

  private func glyphRects(origin: CGPoint) -> [CGRect] {
    glyphs.compactMap { glyph -> CGRect? in
      guard let point = proxy.position(for: (x: glyph.time, y: glyph.price)) else { return nil }
      let side = glyph.side ?? glyphSide ?? TextMeasure.lineHeight(font)
      let y = origin.y + point.y - glyph.lift
      return CGRect(x: origin.x + point.x - side / 2, y: y - side / 2, width: side, height: side)
    }
  }

  /// The plate's font, as `ChartMarkPlate` draws it under this view's text size.
  private var font: PlatformFont {
    #if canImport(AppKit)
    let points = TextMeasure.pointSize(mac: Tokens.Typography.annotationSize, ios: .caption2)
    #else
    let points = TextMeasure.pointSize(.caption2, at: typeSize)
    #endif
    return PlatformFont.monospacedSystemFont(ofSize: points, weight: .bold)
  }

  /// From a mark's centre to its plate: half the mark's glyph and the space Swift Charts left
  /// between a mark and its annotation.
  private func markOffset(_ side: CGFloat?) -> CGFloat { (side ?? TextMeasure.lineHeight(font)) / 2 + Tokens.Space.xxs }

  /// Each spot's label beside its point, a `Space.xxs` gap off it, kept inside `frame`.
  private func spotRects(origin: CGPoint, in frame: CGRect) -> [CGRect] {
    let regular = PlatformFont.monospacedSystemFont(ofSize: font.pointSize, weight: .regular)
    return spots.compactMap { spot -> CGRect? in
      guard let point = proxy.position(for: (x: spot.time, y: spot.price)) else { return nil }
      let size = CGSize(width: TextMeasure.width(spot.text, font: regular) + spot.extra, height: TextMeasure.lineHeight(regular))
      let x = origin.x + point.x
      let left = spot.leading ? x - Tokens.Space.xxs - size.width : x + Tokens.Space.xxs
      let inside = min(max(left, frame.minX), frame.maxX - size.width)
      return CGRect(x: inside, y: origin.y + point.y - size.height / 2, width: size.width, height: size.height)
    }
  }

  /// A `ChartMarkPlate`'s size: its upper-case text in the plate's font, and its padding.
  private func size(_ label: LocalizedStringResource) -> CGSize {
    let text = String(localized: label).uppercased()
    return CGSize(
      width: TextMeasure.width(text, font: font) + Tokens.Space.xs + Tokens.Space.xs,
      height: TextMeasure.lineHeight(font) + Tokens.Space.xxs + Tokens.Space.xxs)
  }
}
