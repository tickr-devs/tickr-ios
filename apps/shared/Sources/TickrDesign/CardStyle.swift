import SwiftUI

/// The shadow of a card that stands over other cards, in both appearances (`tickrCard(lift:)`).
public struct CardLift: Sendable {
  let color: Color
  let radius: CGFloat
  let drop: CGFloat

  /// `radius` and `drop` (how far the shadow falls below the card) are in points.
  public init(color: Color, radius: CGFloat, drop: CGFloat) {
    self.color = color
    self.radius = radius
    self.drop = drop
  }
}

/// A rounded card: hairline border in dark mode; white with a soft blue-tinted shadow in light mode.
public struct CardStyle: ViewModifier {
  @Environment(\.colorScheme) private var scheme
  let radius: CGFloat
  let tint: Color?
  /// The card's fill: `surface`, or `surfaceSunken` for a console-like card (the Mac journal).
  var fill = Palette.surface
  /// The shadow in place of the card's own, for a card over other cards.
  var lift: CardLift?

  public func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    // The fill casts the shadow: a shadow on the content hides AppKit views inside from the pointer.
    content
      .background(shape.fill(fill).shadow(
        color: lift?.color ?? (scheme == .light ? Palette.shadow.opacity(Tokens.Opacity.shadow) : .clear),
        radius: lift?.radius ?? Tokens.Size.shadowRadius, x: 0, y: lift?.drop ?? Tokens.Size.shadowOffset))
      .overlay(shape.strokeBorder(tint.map { $0.opacity(Tokens.Opacity.border) } ?? Palette.separator,
        lineWidth: Tokens.Stroke.thin))
  }
}

public extension View {
  /// Wraps the view in the standard card surface; `lift` replaces its shadow where it stands over
  /// other cards.
  func tickrCard(
    radius: CGFloat = Tokens.Radius.card, tint: Color? = nil, fill: Color = Palette.surface, lift: CardLift? = nil
  ) -> some View {
    modifier(CardStyle(radius: radius, tint: tint, fill: fill, lift: lift))
  }
}
