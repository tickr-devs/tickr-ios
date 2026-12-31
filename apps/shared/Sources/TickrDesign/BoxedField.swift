import SwiftUI

extension View {
  /// A small text field of a fixed width that stands in a row of controls, on the screens the iPad
  /// shares with the Mac. The Mac draws its own; iOS's rounded border is pure black in dark mode,
  /// off the palette, so there `surface` fills the box.
  @ViewBuilder public func boxedField() -> some View {
    #if os(macOS)
    textFieldStyle(.roundedBorder)
    #else
    modifier(BoxedField())
    #endif
  }
}

#if os(iOS)
/// The box of `boxedField()`. A plain field answers in its own line of text only, so a tap anywhere
/// in the box, or within a touch target of it, puts the cursor in the field.
private struct BoxedField: ViewModifier {
  @FocusState private var focused: Bool

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.small, style: .continuous)
    content
      .textFieldStyle(.plain)
      .focused($focused)
      .padding(Tokens.Space.s)
      .background(Palette.surface, in: shape)
      .overlay { shape.strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin).allowsHitTesting(false) }
      .touchReach()
      .onTapGesture { focused = true }
  }
}
#endif
