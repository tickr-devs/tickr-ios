import SwiftUI

/// A ring that fills to `fraction` (0...1) with a soft halo behind it, and then on by `trailing`
/// in `trailingColor` (a day's open result after its closed one). When both parts show, `gap`
/// (a share of the circumference) stays clear between them past their round caps. When a fraction
/// changes the ring animates to it and the halo swells once; nothing moves between changes.
public struct ResultRing<Center: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.figuresStand) private var stands
  @State private var drawn = false
  let fraction: Double
  let color: Color
  let trailing: Double
  let trailingColor: Color
  /// The halo's colour; the ring's own when nil.
  let halo: Color?
  let lineWidth: CGFloat
  /// Clear share of the circumference between the two parts, at each end.
  let gap: Double
  let center: Center

  public init(
    fraction: Double, color: Color, trailing: Double = 0, trailingColor: Color = .clear,
    halo: Color? = nil, lineWidth: CGFloat = Tokens.Stroke.ring, gap: Double = 0, @ViewBuilder center: () -> Center
  ) {
    self.fraction = min(max(fraction, 0), 1)
    self.color = color
    self.trailing = min(max(trailing, 0), 1 - self.fraction)
    self.trailingColor = trailingColor
    self.halo = halo
    self.lineWidth = lineWidth
    self.gap = gap
    self.center = center()
  }

  public var body: some View {
    ZStack {
      Circle()
        .fill(RadialGradient(colors: [(halo ?? color).opacity(Tokens.Opacity.border), .clear], center: .center,
          startRadius: 0, endRadius: Tokens.Size.ringHalo))
        .padding(lineWidth)
        .phaseAnimator([false, true], trigger: reduceMotion ? 0 : fraction) { halo, swelled in
          halo
            .scaleEffect(swelled ? Tokens.Motion.breatheScale : 1)
            .opacity(swelled ? Tokens.Opacity.overlay : Tokens.Opacity.faint)
        } animation: { _ in
          .easeInOut(duration: Tokens.Motion.breatheSeconds)
        }
      Circle().stroke(Palette.separator, lineWidth: lineWidth)
      GeometryReader { geometry in
        // Each part gives up half the clear gap plus its cap's reach at both ends.
        let side = min(geometry.size.width, geometry.size.height)
        let cap = side > 0 ? Double(lineWidth / (side * .pi)) : 0
        let inset = fraction > 0 && trailing > 0 ? (gap + cap) / 2 : 0
        ZStack {
          part(from: fraction + inset, to: fraction + trailing - inset, color: trailingColor)
            .animation(Tokens.Motion.live, value: [fraction, trailing])
          part(from: inset, to: fraction - inset, color: color)
            .animation(Tokens.Motion.live, value: [fraction, trailing])
        }
      }
      center
    }
    .padding(lineWidth / 2)
    .onAppear {
      withAnimation(reduceMotion || stands ? nil : Tokens.Motion.fill) { drawn = true }
    }
  }

  /// One part of the ring, from `start` to `end` of the circumference; it grows from the top while
  /// the ring is first drawn.
  private func part(from start: Double, to end: Double, color: Color) -> some View {
    let shown = end > start
    return Circle()
      .trim(from: drawn && shown ? start : 0, to: drawn && shown ? end : 0)
      .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
      .rotationEffect(RingGeometry.startAngle)
  }
}

/// Fixed geometry of `ResultRing` (kept outside the generic type, which cannot hold statics).
enum RingGeometry {
  /// The ring starts at twelve o'clock.
  static let startAngle = Angle.degrees(-90)
}
