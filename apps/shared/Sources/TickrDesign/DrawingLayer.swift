import SwiftUI
import TickrKit

/// The drawings over the candles, clipped to the plot, and the levels' prices on the scale beside
/// it. While the drawing tool is open it takes the touches on a drawing, and every touch while a kind
/// to draw is chosen; all others go to the chart under it, which scrolls and zooms as ever.
public struct DrawingLayer<Tag: View>: View {
  let session: DrawingSession
  let plane: ChartPlane
  /// The price scale's width beside the plot, in points.
  let scaleWidth: CGFloat
  /// The middles of the chart's own tags on that scale, from the plot's top, and a tag's height, in
  /// points: the levels' tags keep clear of them.
  let tags: [Double]
  let tagHeight: Double
  /// The middle of the touched candle's tag, where the chart draws one under this layer.
  let touched: Double?
  /// How the scale writes a price: a level's tag reads as the labels around it.
  let scaleText: (Double) -> String
  /// A level's price on the scale, drawn as the chart draws its own tags.
  let tag: (_ price: String, _ color: Color) -> Tag
  /// A touch is on the layer.
  @GestureState private var touching = false
  /// The board knows of that touch.
  @State private var began = false

  public init(
    session: DrawingSession, plane: ChartPlane, scaleWidth: CGFloat, tags: [Double], tagHeight: Double,
    touched: Double? = nil, scaleText: @escaping (Double) -> String,
    @ViewBuilder tag: @escaping (_ price: String, _ color: Color) -> Tag
  ) {
    self.session = session
    self.plane = plane
    self.scaleWidth = scaleWidth
    self.tags = tags
    self.tagHeight = tagHeight
    self.touched = touched
    self.scaleText = scaleText
    self.tag = tag
  }

  private var editing: Bool { session.isOpen }

  public var body: some View {
    Canvas { context, _ in
      // A canvas draws past its frame: a line of a zoomed chart would cross the price scale.
      var plot = context
      plot.clip(to: Path(CGRect(origin: .zero, size: plane.size)))
      for drawing in session.board.shown { draw(drawing, in: &plot) }
      if editing, let selected = session.board.shown.first(where: { $0.id == session.board.selection }) {
        handles(selected, in: &context)
      }
    }
    .frame(width: plane.size.width, height: plane.size.height)
    .contentShape(reach)
    .gesture(touch, isEnabled: editing)
    .allowsHitTesting(editing)
    // A touch the system took (a call, a system gesture) puts back what it was changing.
    .onChange(of: touching) { _, now in
      guard !now else { return }
      session.board.cancel()
      began = false
    }
    .overlay(alignment: .topLeading) { levelPrices }
    // The chart under the layer takes the taps beside the drawings; the session tells them apart.
    .onChange(of: plane, initial: true) { _, plane in session.plane = plane }
    .onGeometryChange(for: CGPoint.self, of: { $0.frame(in: .global).origin }, action: { session.corner = $0 })
    .accessibilityHidden(true)
  }

  /// Where a touch is the drawings': everywhere while a kind to draw is chosen, else on and near
  /// each drawing (`ChartPlane.reach`), and never past the plot.
  private var reach: Path {
    guard editing else { return Path() }
    let plot = Path(CGRect(origin: .zero, size: plane.size))
    guard session.board.tool == nil else { return plot }
    var reach: CGPath = CGMutablePath()
    for drawing in session.board.shown { reach = reach.union(plane.reach(of: drawing)) }
    return Path(reach).intersection(plot)
  }

  /// Each level's price on the scale, in its colour and clear of the chart's own tags; none for a
  /// level off the scale.
  private var levelPrices: some View {
    let levels = session.board.shown.filter { $0.kind == .level }
    let places = plane.tagPlaces(levels.map(\.start.price), clearOf: tags, touched: touched, height: tagHeight)
    return ZStack {
      ForEach(Array(zip(levels, places)), id: \.0.id) { level, place in
        if let place {
          tag(scaleText(level.start.price), level.ink.color)
            .position(x: plane.size.width + scaleWidth / 2, y: place)
        }
      }
    }
    .allowsHitTesting(false)
    .onChange(of: places.compactMap { $0.map(plane.price) }, initial: true) { _, tagged in session.tagged = tagged }
  }

  private var touch: some Gesture {
    DragGesture(minimumDistance: 0)
      .updating($touching) { _, touching, _ in touching = true }
      .onChanged { drag in
        if !began { _ = session.board.touch(drag.startLocation, on: plane) }
        began = true
        session.board.drag(to: drag.location, on: plane)
      }
      .onEnded { _ in
        session.board.release(on: plane)
        began = false
      }
  }

  private func draw(_ drawing: ChartDrawing, in context: inout GraphicsContext) {
    let selected = editing && drawing.id == session.board.selection
    let color = drawing.ink.color
    let line = drawing.kind == .fibonacci ? Tokens.Stroke.regular
      : selected ? Tokens.Drawing.selectedLine : Tokens.Drawing.line
    let lines = plane.lines(drawing)
    if let fill = inside(drawing, lines) {
      context.fill(fill, with: .color(color.opacity(Tokens.Drawing.fill)))
      if drawing.kind == .area { context.stroke(fill, with: .color(color), lineWidth: line) }
    }
    for (from, to) in lines {
      context.stroke(Path { path in
        path.move(to: from)
        path.addLine(to: to)
      }, with: .color(color), lineWidth: line)
    }
    if drawing.kind == .fibonacci { name(drawing, lines, in: &context) }
  }

  /// The area's box, or the space between a channel's lines.
  private func inside(_ drawing: ChartDrawing, _ lines: [(from: CGPoint, to: CGPoint)]) -> Path? {
    switch drawing.kind {
    case .area: return plane.box(drawing).map { Path($0) }
    case .channel:
      guard let first = lines.first, let second = lines.last else { return nil }
      return Path { path in
        path.addLines([first.from, first.to, second.to, second.from])
        path.closeSubpath()
      }
    case .trend, .level, .ray, .fibonacci: return nil
    }
  }

  /// "61.8%  12.34" at each retracement (`ChartPlane.namePlaces`).
  private func name(
    _ drawing: ChartDrawing, _ lines: [(from: CGPoint, to: CGPoint)], in context: inout GraphicsContext
  ) {
    let words = ChartDrawing.retracements.map { share in
      let price = Money.price(Money.decimal(drawing.price(at: share)))
      let words = DrawingWords.retracement(
        Percent.plain(fraction: Money.decimal(share), fractionDigits: Tokens.Drawing.retracementDigits), price)
      return context.resolve(
        Text(words).font(Tokens.Typography.annotation).foregroundStyle(drawing.ink.color))
    }
    let places = plane.namePlaces(lines, words: words.map { $0.measure(in: plane.size) }, margin: Tokens.Space.xs)
    for (words, place) in zip(words, places) {
      if let place { context.draw(words, at: place.origin, anchor: .topLeading) }
    }
  }

  /// The handles inside the plot, whole at its edge too.
  private func handles(_ drawing: ChartDrawing, in context: inout GraphicsContext) {
    let side = Tokens.Drawing.handle
    let inside = CGRect(origin: .zero, size: plane.size)
    for (_, point) in plane.handles(drawing) where inside.contains(point) {
      let circle = Path(ellipseIn: CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side))
      context.fill(circle, with: .color(Palette.surface))
      context.stroke(circle, with: .color(drawing.ink.color), lineWidth: Tokens.Stroke.bold)
    }
  }
}

/// A plain price of the scale, hidden while a level's tag stands over it (`DrawingSession.tagged`).
/// It reads the session itself, so a level under a finger does not draw the chart again.
public struct ScalePrice<Label: View>: View {
  let session: DrawingSession
  let price: Double
  /// How near a tag may come before the two overlap, in prices (`AxisLabels.clearance`).
  let clearance: Double
  @ViewBuilder let label: Label

  public init(_ price: Double, session: DrawingSession, clearance: Double, @ViewBuilder label: () -> Label) {
    self.price = price
    self.session = session
    self.clearance = clearance
    self.label = label()
  }

  public var body: some View {
    let shows = AxisLabels.shows(price, tags: session.tagged, clearance: clearance)
    label
      .opacity(shows ? 1 : 0)
      .accessibilityHidden(!shows)
  }
}

public extension ChartDrawing.Ink {
  var color: Color {
    switch self {
    case .cyan: Palette.cyan
    case .amber: Palette.warning
    case .violet: Palette.highlight
    case .orange: Palette.orange
    case .blue: Palette.info
    }
  }
}

public extension Tokens {
  /// Sizes of the drawings on the chart and of their bar, in points.
  enum Drawing {
    /// A drawing's line, and the selected one's.
    public static let line: CGFloat = 1.7
    public static let selectedLine: CGFloat = 2.4
    /// Opacity of an area's or a channel's inside.
    public static let fill = 0.12
    /// A selected drawing's handle, its diameter.
    public static let handle: CGFloat = 12
    #if os(iOS)
    /// A colour's circle in the bar.
    public static let ink: CGFloat = 22
    /// Between two colours' faces: their centres stand a touch target apart, so a finger's areas
    /// meet and never overlap.
    static let inkGap = Tokens.Size.touchTarget - ink - Tokens.Space.xs - Tokens.Space.xs
    #else
    /// A colour's circle in the bar: with the ring around it as tall as the row's buttons.
    public static let ink = Tokens.Size.iconButtonCompact - Tokens.Space.xs - Tokens.Space.xs
    /// Between two colours' faces: the Mac clicks the face itself.
    static let inkGap = Tokens.Space.xs
    #endif
    /// Decimals of a retracement's percent ("61.8%").
    public static let retracementDigits = 1
    /// Kinds across in the narrow bar's choice.
    public static let kindColumns = 3
  }
}
