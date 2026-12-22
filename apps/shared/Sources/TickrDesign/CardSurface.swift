import SwiftUI

/// The app background: flat dark ink in dark mode; in light mode a pale blue-grey with two soft
/// indigo and teal glows in the corners, as on the canvas.
public struct TickrBackground: View {
  @Environment(\.colorScheme) private var scheme

  /// How far each light-mode glow reaches from its centre, in points.
  static let glowRadius: CGFloat = 420
  /// Centre of the teal glow: the right edge, a fifth of the way down.
  static let tealGlowCenter = UnitPoint(x: 1, y: 0.2)

  public init() {}

  public var body: some View {
    ZStack {
      Palette.background
      if scheme == .light {
        RadialGradient(
          colors: [Palette.glowIndigo.opacity(Tokens.Opacity.glow), .clear],
          center: .topLeading, startRadius: 0, endRadius: Self.glowRadius)
        RadialGradient(
          colors: [Palette.glowTeal.opacity(Tokens.Opacity.glow), .clear],
          center: Self.tealGlowCenter, startRadius: 0, endRadius: Self.glowRadius)
      }
    }
    .ignoresSafeArea()
  }
}

/// A rounded card: hairline border in dark mode; white with a soft blue-tinted shadow in light mode.
public struct CardStyle: ViewModifier {
  @Environment(\.colorScheme) private var scheme
  let radius: CGFloat
  let tint: Color?
  /// The card's fill: `surface`, or `surfaceSunken` for a console-like card (the Mac journal).
  var fill = Palette.surface

  public func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    // The fill casts the shadow: a shadow on the content hides AppKit views inside from the pointer.
    content
      .background(shape.fill(fill).shadow(
        color: scheme == .light ? Palette.shadow.opacity(Tokens.Opacity.shadow) : .clear,
        radius: Tokens.Size.shadowRadius, x: 0, y: Tokens.Size.shadowOffset))
      .overlay(shape.strokeBorder(tint.map { $0.opacity(Tokens.Opacity.border) } ?? Palette.separator,
        lineWidth: Tokens.Stroke.thin))
  }
}

public extension View {
  /// Wraps the view in the standard card surface.
  func tickrCard(radius: CGFloat = Tokens.Radius.card, tint: Color? = nil, fill: Color = Palette.surface) -> some View {
    modifier(CardStyle(radius: radius, tint: tint, fill: fill))
  }
}

/// The small uppercase monospaced section label used on every card. Its title is a localization
/// key (String Catalog), shown uppercase in the person's language.
public struct CardLabel: View {
  let title: Text
  let color: Color

  public init(_ title: LocalizedStringResource, color: Color = Palette.textLabel) {
    self.title = Text(title)
    self.color = color
  }

  /// Text that is already localized or is data (a symbol). Prefer the localized initializer.
  @_disfavoredOverload
  public init(_ text: String, color: Color = Palette.textLabel) {
    self.title = Text(verbatim: text)
    self.color = color
  }

  public var body: some View {
    title
      .textCase(.uppercase)
      .font(Tokens.Typography.label)
      .tracking(Tokens.Typography.labelTracking)
      .foregroundStyle(color)
      .accessibilityAddTraits(.isHeader)
  }
}
