import SwiftUI

/// A symbol on a small rounded tile: a settings row's icon, a channel's or a check's mark beside its
/// words. Decorative: the words beside it carry the meaning.
///
/// The glyph is drawn in a text style, so it grows with the person's text size; the tile grows with
/// it in the same proportion (`@ScaledMetric`), so the glyph always sits inside its tile. A fixed
/// tile let an accessibility-size glyph spill past it, and a white glyph on a light card then read
/// as a fragment without its colour. Both stop growing at `largestText`: past it the tile, about
/// 100 pt at the largest size, would crowd the words of a phone's row.
public struct SymbolTile<Ink: ShapeStyle, Fill: ShapeStyle>: View {
  /// Largest text size the tile and its glyph follow.
  public static var largestText: DynamicTypeSize { .accessibility1 }

  private let symbol: String
  private let font: Font
  private let ink: Ink
  private let fill: Fill
  private let radius: CGFloat
  private let side: CGFloat
  private let style: Font.TextStyle

  /// - Parameters:
  ///   - font: the glyph's text style; a caption-sized one fits the tile at every text size.
  ///   - radius: the tile's corner at the default text size; it scales with the tile.
  ///   - side: the tile's side at the default text size, in points.
  ///   - style: the text style the tile grows with. A glyph that nearly fills its tile names its own:
  ///     below the default text size a caption's tile shrinks faster than a body glyph.
  public init(
    _ symbol: String, font: Font = Tokens.Typography.caption.weight(.semibold), ink: Ink, fill: Fill,
    radius: CGFloat = Tokens.Radius.small, side: CGFloat = Tokens.Size.iconButtonCompact,
    style: Font.TextStyle = .caption
  ) {
    self.symbol = symbol
    self.font = font
    self.ink = ink
    self.fill = fill
    self.radius = radius
    self.side = side
    self.style = style
  }

  public var body: some View {
    SymbolTileFace(symbol: symbol, font: font, ink: ink, fill: fill, baseRadius: radius, baseSide: side, style: style)
      .dynamicTypeSize(...Self.largestText)
      .accessibilityHidden(true)
  }
}

/// The tile itself, inside the size cap so its scaled metrics read the capped text size.
private struct SymbolTileFace<Ink: ShapeStyle, Fill: ShapeStyle>: View {
  let symbol: String
  let font: Font
  let ink: Ink
  let fill: Fill
  @ScaledMetric private var side: CGFloat
  @ScaledMetric private var scale: CGFloat
  private let baseRadius: CGFloat

  init(
    symbol: String, font: Font, ink: Ink, fill: Fill, baseRadius: CGFloat, baseSide: CGFloat, style: Font.TextStyle
  ) {
    self.symbol = symbol
    self.font = font
    self.ink = ink
    self.fill = fill
    self.baseRadius = baseRadius
    _side = ScaledMetric(wrappedValue: baseSide, relativeTo: style)
    _scale = ScaledMetric(wrappedValue: 1, relativeTo: style)
  }

  var body: some View {
    Image(systemName: symbol)
      .font(font)
      .foregroundStyle(ink)
      .frame(width: side, height: side)
      .background(fill, in: RoundedRectangle(cornerRadius: baseRadius * scale, style: .continuous))
  }
}
