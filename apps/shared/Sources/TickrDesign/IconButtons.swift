import SwiftUI

// MARK: - icon buttons

/// A round button holding one SF Symbol: refresh, settings, close, an alarm action. Give it an
/// accessibility label (a `Label` whose title is read by VoiceOver and hidden on screen). On iOS
/// it answers taps over `Size.touchTarget` around the circle. `filled` is the library's filled icon
/// button (the accent fill, as a tip's "›" or a "✓ Done").
public struct IconButtonStyle: ButtonStyle {
  let tone: Tone
  let compact: Bool
  let filled: Bool

  public init(_ tone: Tone = .neutral, compact: Bool = false, filled: Bool = false) {
    self.tone = tone
    self.compact = compact
    self.filled = filled
  }

  public func makeBody(configuration: Configuration) -> some View {
    IconButtonBody(configuration: configuration, tone: tone, compact: compact, filled: filled)
  }
}

private struct IconButtonBody: View {
  @Environment(\.isEnabled) private var enabled
  @State private var hovered = false
  let configuration: ButtonStyleConfiguration
  let tone: Tone
  let compact: Bool
  let filled: Bool
  /// The least room for the symbol, which grows with the text: at the largest text sizes it passes
  /// the circle's own side, and the circle grows with it.
  @ScaledMetric(relativeTo: .subheadline) private var symbolRoom = Tokens.Size.glyph
  @ScaledMetric(relativeTo: .footnote) private var compactSymbolRoom = Tokens.Size.glyphCompact

  /// Largest text size the glyph grows to: the circle keeps its size, so a larger glyph would
  /// reach past its edge.
  static let largestGlyph = DynamicTypeSize.xxLarge

  var body: some View {
    let side = compact ? max(Tokens.Size.iconButtonCompact, compactSymbolRoom) : max(Tokens.Size.iconButton, symbolRoom)
    let neutral = tone == .neutral
    let active = enabled && (hovered || configuration.isPressed)
    configuration.label
      .labelStyle(.iconOnly)
      .font(compact ? Tokens.Typography.symbolCompact : Tokens.Typography.symbol)
      .dynamicTypeSize(...Self.largestGlyph)
      .foregroundStyle(filled ? Palette.onAccent : neutral ? Palette.textPrimary : tone.text)
      .frame(width: side, height: side)
      .background(Circle().fill(filled
        ? Palette.accentFill
        : neutral
          ? (active ? Palette.accent.opacity(Tokens.Opacity.wash) : Palette.surfaceSunken)
          : tone.fill.opacity(active ? Tokens.Opacity.glow : Tokens.Opacity.wash)))
      .overlay(Circle().fill(filled && active ? Palette.sheen.opacity(Tokens.Opacity.glow) : .clear))
      .overlay(Circle().strokeBorder(filled ? .clear : neutral && !active ? Palette.separatorStrong
        : (neutral ? Palette.accent : tone.fill).opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin))
      #if os(iOS)
      // Around a smaller circle the touch target is still the HIG's 44 points.
      .frame(minWidth: Tokens.Size.touchTarget, minHeight: Tokens.Size.touchTarget)
      .contentShape(Rectangle())
      #else
      .contentShape(Circle())
      #endif
      .opacity(enabled ? 1 : Tokens.Opacity.faint)
      .scaleEffect(configuration.isPressed ? Tokens.Motion.pressScale : 1)
      .animation(Tokens.Motion.quick, value: configuration.isPressed)
      .animation(Tokens.Motion.quick, value: hovered)
      .onHover { hovered = $0 }
  }
}

public extension ButtonStyle where Self == IconButtonStyle {
  /// `.buttonStyle(.icon())`, `.buttonStyle(.icon(.loss))`.
  static func icon(_ tone: Tone = .neutral, compact: Bool = false, filled: Bool = false) -> IconButtonStyle {
    IconButtonStyle(tone, compact: compact, filled: filled)
  }
}
