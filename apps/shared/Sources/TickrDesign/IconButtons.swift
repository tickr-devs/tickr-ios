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

/// The symbol of a round icon button in the square its circle fills. The symbol grows with the text:
/// once it needs more room than the circle has, at the largest text sizes, the circle grows with it.
struct IconCircle: ViewModifier {
  let compact: Bool
  @ScaledMetric(relativeTo: .subheadline) private var room = Tokens.Size.iconButtonSymbolRoom
  @ScaledMetric(relativeTo: .footnote) private var compactRoom = Tokens.Size.iconButtonCompactSymbolRoom

  func body(content: Content) -> some View {
    let side = compact ? max(Tokens.Size.iconButtonCompact, compactRoom) : max(Tokens.Size.iconButton, room)
    content
      .font(compact ? Tokens.Typography.symbolCompact : Tokens.Typography.symbol)
      .frame(width: side, height: side)
  }
}

private struct IconButtonBody: View {
  @Environment(\.isEnabled) private var enabled
  @State private var hovered = false
  let configuration: ButtonStyleConfiguration
  let tone: Tone
  let compact: Bool
  let filled: Bool

  var body: some View {
    let neutral = tone == .neutral
    let active = enabled && (hovered || configuration.isPressed)
    configuration.label
      .labelStyle(.iconOnly)
      .foregroundStyle(filled ? Palette.onAccent : neutral ? Palette.textPrimary : tone.text)
      .modifier(IconCircle(compact: compact))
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
