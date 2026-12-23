import SwiftUI
import TickrKit

/// The drawings over the candles, clipped to the plot. While the drawing tool is open it also takes
/// the finger or the pointer; closed, every touch goes to the chart under it.
public struct DrawingLayer: View {
  @Binding var board: DrawingBoard
  let plane: ChartPlane
  let editing: Bool
  /// A touch is on the layer.
  @GestureState private var touching = false
  /// The board knows of that touch.
  @State private var began = false

  public init(board: Binding<DrawingBoard>, plane: ChartPlane, editing: Bool) {
    _board = board
    self.plane = plane
    self.editing = editing
  }

  public var body: some View {
    Canvas { context, _ in
      for drawing in board.shown { draw(drawing, in: &context) }
    }
    .frame(width: plane.size.width, height: plane.size.height)
    .contentShape(.rect)
    .gesture(touch, isEnabled: editing)
    .allowsHitTesting(editing)
    // A touch the system took (a call, a system gesture) puts back what it was changing.
    .onChange(of: touching) { _, now in
      guard !now else { return }
      board.cancel()
      began = false
    }
    .accessibilityHidden(true)
  }

  private var touch: some Gesture {
    DragGesture(minimumDistance: 0)
      .updating($touching) { _, touching, _ in touching = true }
      .onChanged { drag in
        if !began { _ = board.touch(drag.startLocation, on: plane) }
        began = true
        board.drag(to: drag.location, on: plane)
      }
      .onEnded { _ in
        board.release(on: plane)
        began = false
      }
  }

  private func draw(_ drawing: ChartDrawing, in context: inout GraphicsContext) {
    let selected = editing && drawing.id == board.selection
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
    if selected { handles(drawing, in: &context) }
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

  /// "61.8%  12.34" over each retracement.
  private func name(
    _ drawing: ChartDrawing, _ lines: [(from: CGPoint, to: CGPoint)], in context: inout GraphicsContext
  ) {
    for (share, line) in zip(ChartDrawing.retracements, lines) {
      let price = Money.price(Money.decimal(drawing.price(at: share)))
      let words = DrawingWords.retracement(
        Percent.plain(fraction: Money.decimal(share), fractionDigits: Tokens.Drawing.retracementDigits), price)
      context.draw(
        Text(words).font(Tokens.Typography.annotation).foregroundStyle(drawing.ink.color),
        at: CGPoint(x: line.from.x + Tokens.Space.xs, y: line.from.y), anchor: .bottomLeading)
    }
  }

  private func handles(_ drawing: ChartDrawing, in context: inout GraphicsContext) {
    let side = Tokens.Drawing.handle
    for (_, point) in plane.handles(drawing) {
      let circle = Path(ellipseIn: CGRect(x: point.x - side / 2, y: point.y - side / 2, width: side, height: side))
      context.fill(circle, with: .color(Palette.surface))
      context.stroke(circle, with: .color(drawing.ink.color), lineWidth: Tokens.Stroke.bold)
    }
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
    /// A colour's circle in the bar.
    public static let ink: CGFloat = 22
    /// Decimals of a retracement's percent ("61.8%").
    public static let retracementDigits = 1
  }
}
