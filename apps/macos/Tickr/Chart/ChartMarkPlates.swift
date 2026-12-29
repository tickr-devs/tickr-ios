import Charts
import SwiftUI
import TickrDesign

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

  /// A price line's label ("POS 31 @ 31.19"), kept inside the plot; the marks' plates go around
  /// it. It stands on its line where the line begins (`since`), right after a mark it would hide
  /// there, or, without a beginning, at the left edge of the plot on screen, centred on its price.
  public struct Level {
    let price: Double
    let label: LocalizedStringResource
    let color: Color
    let textColor: Color
    let since: Date?

    public init(price: Double, label: LocalizedStringResource, color: Color, textColor: Color, since: Date? = nil) {
      self.price = price
      self.since = since
      self.label = label
      self.color = color
      self.textColor = textColor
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
  /// The pieces of the line the chart draws in place of candles (`pieces(of:)`); empty with candles.
  let line: [Column]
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
  /// The button over the plot (`coversPlates`), in `space`: the labels and plates keep clear of it.
  let cover: CGRect?
  /// The stretch of time a scrolling chart shows at once (`ChartProxy.shownPlot`).
  let window: TimeInterval?
  /// The coordinate space `cover` is in: the view that holds both the chart and the button names it.
  public nonisolated static let space = "chart.plates"
  /// The text size the plates are drawn at: a chart caps it below the system's setting, and the
  /// plates are measured at the size they are drawn at.
  @Environment(\.dynamicTypeSize) private var typeSize

  public init(
    plates: [Plate], columns: [Column], line: [Column] = [], glyphs: [Glyph], levels: [Level] = [], spots: [Spot] = [],
    proxy: ChartProxy, glyphSide: CGFloat? = nil, cover: CGRect? = nil,
    window: TimeInterval? = nil
  ) {
    self.plates = plates
    self.columns = columns
    self.line = line
    self.glyphs = glyphs
    self.levels = levels
    self.spots = spots
    self.proxy = proxy
    self.glyphSide = glyphSide
    self.cover = cover
    self.window = window
  }

  public var body: some View {
    GeometryReader { geometry in
      if let plotFrame = proxy.plotFrame {
        let plot = geometry[plotFrame]
        // The part of the plot on screen: the price pane's plot is as wide as the whole day.
        if let frame = proxy.shownPlot(in: geometry, window: window) {
          let origin = geometry.frame(in: .named(Self.space)).origin
          let button = cover.map { $0.offsetBy(dx: -origin.x, dy: -origin.y) }
          let lines = levelRects(origin: plot.origin, in: frame, before: button)
          ForEach(levels.indices, id: \.self) { index in
            if let rect = lines[index] {
              let level = levels[index]
              ChartMarkPlate(level.label, color: level.color, textColor: level.textColor)
                .position(x: rect.midX, y: rect.midY)
            }
          }
          let centres = MarkPlateLayout.place(
            items(origin: plot.origin),
            avoiding: .init(candles: rects(columns, origin: plot.origin), line: rects(line, origin: plot.origin),
              glyphs: glyphRects(origin: plot.origin)),
            in: frame, offset: markOffset(glyphSide), gap: Tokens.Space.xxs,
            reserved: (lines + [button]).compactMap { $0 } + spotRects(origin: plot.origin, in: frame))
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

  /// Each level's label as `MarkPlateLayout.lineLabels` places it; nil for one not drawn. The label
  /// of a line with a beginning starts after a mark it would hide there (the position's own entry
  /// stands on its line), and stays over the mark only when the plot ends first or when it would
  /// run into the button or a spot's price.
  private func levelRects(origin: CGPoint, in frame: CGRect, before button: CGRect?) -> [CGRect?] {
    let marks = glyphRects(origin: origin)
    let kept = [button].compactMap { $0 } + spotRects(origin: origin, in: frame)
    let labels = MarkPlateLayout.lineLabels(levels.map { level in
      MarkPlateLayout.LineLabel(
        line: proxy.position(forY: level.price).map { origin.y + $0 },
        start: level.since.flatMap { proxy.position(forX: $0) }.map { origin.x + $0 },
        size: size(level.label))
    }, in: frame, before: button, gap: Tokens.Space.xxs)
    return zip(levels, labels).map { level, label in
      guard let label, level.since != nil else { return label }
      return MarkPlateLayout.moved(label, past: marks, clearOf: kept, in: frame, gap: Tokens.Space.xxs)
    }
  }

  /// The line through `closes` as its pieces, each from one close to the next.
  public nonisolated static func pieces(of closes: [(time: Date, price: Double)]) -> [Column] {
    zip(closes, closes.dropFirst()).map { from, to in
      Column(start: from.time, end: to.time, low: min(from.price, to.price), high: max(from.price, to.price))
    }
  }

  private func rects(_ columns: [Column], origin: CGPoint) -> [CGRect] {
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

extension View {
  /// Reports this button's frame over a chart, for `ChartMarkPlates`' `cover`. The last frame stays when
  /// the button goes, and the chart passes it on only while it shows the button: panes drawn anew
  /// (`drawnAnewAfterZoom`) bring a new button before the old one goes, whose farewell would forget
  /// the new one's frame.
  public func coversPlates(_ cover: Binding<CGRect?>) -> some View {
    onGeometryChange(for: CGRect.self) { proxy in
      proxy.frame(in: .named(ChartMarkPlates.space))
    } action: { frame in
      cover.wrappedValue = frame
    }
  }
}
