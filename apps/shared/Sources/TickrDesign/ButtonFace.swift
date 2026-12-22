import SwiftUI

// The one face of every text button (mockup board ButtonLib): a single line, a symbol before its
// words in the same colour, on a flat fill with no border, tile or gradient. Action cards, command
// buttons and the primary and secondary buttons all draw it, so a change here reaches them all.

/// How a button is filled.
enum ButtonLook: Hashable {
  /// A soft tint of the tone with the tone's words: the bot's commands.
  case tinted(Tone)
  /// A quiet grey: the second choice.
  case neutral
  /// Solid, for the one main action of a view and its success.
  case solid(fill: Color, ink: Color)

  /// The words and the symbol. While the button is lit or being held its tint is deeper, so the
  /// words move towards the primary text and stay readable.
  func ink(deep: Bool) -> Color {
    switch self {
    case .tinted(let tone):
      deep ? tone.text.mix(with: Palette.textPrimary, by: Tokens.Buttons.deepInk, in: .device) : tone.text
    case .neutral: Palette.textPrimary
    case .solid(_, let ink): ink
    }
  }
}

/// Lays a button's label out and fills it. `progress` is a hold's share from 0 to 1, drawn from the
/// leading edge under the words; `refused` turns it amber while it drains.
struct ButtonFace: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  #if os(iOS)
  @Environment(\.horizontalSizeClass) private var width
  #endif
  @State private var hovered = false
  let look: ButtonLook
  let pressed: Bool
  let enabled: Bool
  /// Whether it answers the pointer: a command on its way does not.
  var answers = true
  /// Least height in points; nil takes the platform's (`Tokens.Buttons.height`).
  var height: CGFloat?
  var radius: CGFloat = Tokens.Buttons.radius
  var side: CGFloat = Tokens.Buttons.side
  /// Takes its cell's whole width and height.
  var fills = false
  var progress: CGFloat = 0
  var refused = false

  func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    let down = pressed && enabled && answers
    let lit = hovered && enabled && answers
    content
      .foregroundStyle(look.ink(deep: down || lit || progress > 0))
      .multilineTextAlignment(.center)
      .padding(.horizontal, side)
      .padding(.vertical, Tokens.Space.xs)
      .frame(maxWidth: fills ? .infinity : nil, minHeight: height ?? standardHeight)
      .background { hold.clipShape(shape) }
      .background { fill(shape, down: down, lit: lit) }
      .contentShape(shape)
      .opacity(enabled ? 1 : Tokens.Buttons.disabledOpacity)
      .scaleEffect(down && !reduceMotion ? Tokens.Buttons.pressedScale : 1)
      .animation(Tokens.Motion.quick, value: down)
      .animation(Tokens.Motion.quick, value: lit)
      .onHover { hovered = $0 }
  }

  private var standardHeight: CGFloat {
    #if os(iOS)
    width == .regular ? Tokens.Buttons.wideHeight : Tokens.Buttons.height
    #else
    Tokens.Buttons.height
    #endif
  }

  @ViewBuilder private func fill(_ shape: RoundedRectangle, down: Bool, lit: Bool) -> some View {
    switch look {
    case .tinted(let tone):
      let tint = down ? Tokens.Buttons.tintPressed : lit ? Tokens.Buttons.tintHover : Tokens.Buttons.tint
      // On the card's surface wherever it stands, so the words keep their contrast.
      shape.fill(Palette.surface).overlay(shape.fill(tone.fill.opacity(tint)))
    case .neutral:
      let shade = down ? Tokens.Buttons.shadePressed : lit ? Tokens.Buttons.shadeHover : Tokens.Buttons.shade
      shape.fill(Palette.textPrimary.opacity(shade))
    case .solid(let fill, _):
      shape.fill(fill)
        .overlay(shape.fill(Palette.textPrimary.opacity(down || lit ? Tokens.Buttons.solidShade : 0)))
    }
  }

  /// The hold's fill, as wide as the hold has run.
  private var hold: some View {
    Rectangle()
      .fill((refused ? Palette.warning : holdColor).opacity(Tokens.Buttons.holdFill))
      .scaleEffect(x: progress, anchor: .leading)
      .allowsHitTesting(false)
  }

  private var holdColor: Color {
    switch look {
    case .tinted(let tone): tone.fill
    case .neutral: Palette.textPrimary
    case .solid(_, let ink): ink
    }
  }
}

/// A button's words: the symbol (a spinner while the command waits, a checkmark once done) and the
/// title, wrapping rather than cut, then an optional short detail ("Hold", "2 positions").
struct ButtonWords<Icon: View, Title: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  var detail: Text?
  @ViewBuilder let icon: Icon
  @ViewBuilder let title: Title

  var body: some View {
    // At accessibility text sizes the detail takes a line of its own, so the title keeps the width.
    let layout = typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(spacing: Tokens.Space.xs)) : AnyLayout(HStackLayout(spacing: Tokens.Buttons.gap))
    layout {
      HStack(spacing: Tokens.Buttons.gap) {
        icon.accessibilityHidden(true)
        title.fixedSize(horizontal: false, vertical: true)
      }
      if let detail {
        detail.font(Tokens.Buttons.detail).fixedSize()
      }
    }
  }
}
