import SwiftUI

extension View {
  /// A small text field in a box beside a card's controls. The Mac draws its own; iOS's rounded
  /// border is pure black in dark mode, off the palette, so there the card's surface fills it.
  @ViewBuilder public func boxedField() -> some View {
    #if os(macOS)
    textFieldStyle(.roundedBorder)
    #else
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.small, style: .continuous)
    textFieldStyle(.plain)
      .padding(Tokens.Space.s)
      .background(Palette.surface, in: shape)
      .overlay { shape.strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin) }
    #endif
  }
}
