import SwiftUI
import TickrKit

// The one face of every text button (mockup board ButtonLib): clear glass with light on its rim, a
// coloured tile with the symbol at its leading edge, the title in the primary text and, under it
// inside the button, a second line with its state. Action cards, command buttons and the primary
// and secondary buttons all draw it, so a change here reaches them all.

/// How a button is filled.
enum ButtonLook: Hashable {
  /// Clear glass; the tone colours only the symbol's tile and the hold's fill.
  case glass(Tone)
  /// Solid, for the one main action of a view and its success.
  case solid(fill: Color, ink: Color)

  /// The title's colour, and a symbol's outside a tile.
  var ink: Color {
    switch self {
    case .glass: Palette.textPrimary
    case .solid(_, let ink): ink
    }
  }

  var isGlass: Bool {
    if case .glass = self { true } else { false }
  }
}

extension Tone {
  /// The fill of a button's tile and of its hold: deep enough for a white symbol.
  var tileSwatch: Swatch {
    switch self {
    case .neutral: .tileNeutral
    case .accent: .tileAccent
    case .profit: .tileProfit
    case .loss, .series: .tileLoss
    case .warning: .tileWarning
    case .info: .tileInfo
    case .highlight: .tileHighlight
    }
  }

  /// The symbol on the tile: white, dark on amber.
  var tileGlyph: Color { self == .warning ? Palette.onWarningTile : Palette.sheen }
}

// MARK: - sizes

/// The measures of a button in its place.
struct ButtonSize {
  /// Least height and the tile's side, in points.
  let height: CGFloat
  let tile: CGFloat
  /// Padding beside the words, and the space between tile and words, in points.
  let side: CGFloat
  let gap: CGFloat

  var radius: CGFloat { height * Tokens.Buttons.cornerShare }
  /// The tile's distance from the button's edge: the same on all three sides.
  var inset: CGFloat { (height - tile) / 2 }
}

/// The button sizes where a view stands: taller on the iPhone than where there is room across.
@propertyWrapper
struct ButtonSizes: DynamicProperty {
  #if os(iOS)
  @Environment(\.horizontalSizeClass) private var width
  #endif

  init() {}

  var wrappedValue: (_ small: Bool) -> ButtonSize {
    #if os(iOS)
    let wide = width == .regular
    #else
    let wide = false
    #endif
    return { small in Self.size(small: small, wide: wide) }
  }

  static func size(small: Bool, wide: Bool) -> ButtonSize {
    if small {
      return ButtonSize(height: Tokens.Buttons.smallHeight, tile: Tokens.Buttons.smallTile,
        side: Tokens.Buttons.smallSide, gap: Tokens.Buttons.smallGap)
    }
    #if os(iOS)
    if wide {
      return ButtonSize(height: Tokens.Buttons.wideHeight, tile: Tokens.Buttons.wideTile,
        side: Tokens.Buttons.side, gap: Tokens.Buttons.gap)
    }
    #endif
    return ButtonSize(height: Tokens.Buttons.height, tile: Tokens.Buttons.tile, side: Tokens.Buttons.side,
      gap: Tokens.Buttons.gap)
  }
}

// MARK: - the face

/// Lays a button's label out and draws the glass (or the solid fill) under it. `progress` is a
/// hold's share from 0 to 1, drawn from the leading edge under the words; `refused` turns it amber
/// while it drains.
struct ButtonFace: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var scheme
  @ButtonSizes private var sizes
  @State private var hovered = false
  let look: ButtonLook
  let pressed: Bool
  let enabled: Bool
  /// Whether it answers the pointer: a command on its way does not.
  var answers = true
  /// A button in a row or a card's header.
  var small = false
  /// Takes its cell's whole width and height; a glass one then starts at the leading edge.
  var fills = false
  var progress: CGFloat = 0
  var refused = false

  func body(content: Content) -> some View {
    let size = sizes(small)
    let shape = RoundedRectangle(cornerRadius: size.radius, style: .continuous)
    let down = pressed && enabled && answers
    let lit = hovered && enabled && answers
    let leads = fills && look.isGlass
    content
      .foregroundStyle(!enabled && look.isGlass ? Palette.textTertiary : look.ink)
      .multilineTextAlignment(leads ? .leading : .center)
      .padding(.horizontal, size.side)
      .padding(.vertical, Tokens.Space.xs)
      .frame(maxWidth: fills ? .infinity : nil, minHeight: size.height, alignment: leads ? .leading : .center)
      .background { hold.clipShape(shape) }
      .background { fill(shape, down: down, lit: lit) }
      .overlay { rim(shape) }
      .contentShape(shape)
      // Switched off, glass keeps its words readable (grey, with the reason); a solid fill fades.
      .opacity(enabled || look.isGlass ? 1 : Tokens.Buttons.disabledOpacity)
      .scaleEffect(down && !reduceMotion ? (progress > 0 ? Tokens.Buttons.heldScale : Tokens.Buttons.pressedScale) : 1)
      .animation(Tokens.Motion.quick, value: down)
      .animation(Tokens.Motion.quick, value: lit)
      .animation(Tokens.Motion.quick, value: enabled)
      .onHover { hovered = $0 }
  }

  /// The fill stands on the card's surface wherever the button is, so the words keep their contrast.
  private func fill(_ shape: RoundedRectangle, down: Bool, lit: Bool) -> some View {
    let dark = scheme == .dark
    let shade = down ? Tokens.Buttons.pressedShade : lit ? Tokens.Buttons.hoverShade : 0
    let base: Color = switch look {
    case .glass: Palette.surface
    case .solid(let fill, _): fill
    }
    let drop = dark ? Palette.scrim.opacity(Tokens.Buttons.dropDark) : Palette.shadow.opacity(Tokens.Buttons.dropLight)
    return shape
      .fill(base.shadow(.drop(color: enabled ? drop : .clear, radius: Tokens.Buttons.dropRadius,
        y: Tokens.Buttons.dropOffset)))
      .overlay(shape.fill(Palette.sheen.opacity(dark && look.isGlass ? Tokens.Buttons.glassDark : 0)))
      .overlay(shape.fill(Palette.textPrimary.opacity(shade)))
  }

  /// Light on the glass's edge: bright where it falls and again where it leaves in dark mode, a soft
  /// darker line below in light mode.
  private func rim(_ shape: RoundedRectangle) -> some View {
    let dark = scheme == .dark
    let line = dark
      ? LinearGradient(stops: zip(Tokens.Buttons.rimDark, Tokens.Buttons.rimStops).map { light, place in
        Gradient.Stop(color: Palette.sheen.opacity(light), location: place)
      }, startPoint: .topLeading, endPoint: .bottomTrailing)
      : LinearGradient(colors: Tokens.Buttons.rimLight.map { Palette.textPrimary.opacity($0) },
        startPoint: .top, endPoint: .bottom)
    return shape.strokeBorder(line, lineWidth: Tokens.Stroke.thin)
      .opacity(enabled ? 1 : Tokens.Buttons.rimOff)
      .allowsHitTesting(false)
  }

  /// The hold's fill, as wide as the hold has run.
  private var hold: some View {
    Rectangle()
      .fill(refused ? Color(Tone.warning.tileSwatch) : holdColor)
      .opacity(Tokens.Buttons.holdFill)
      .scaleEffect(x: progress, anchor: .leading)
      .allowsHitTesting(false)
  }

  private var holdColor: Color {
    switch look {
    case .glass(let tone): Color(tone.tileSwatch)
    case .solid(_, let ink): ink
    }
  }
}

// MARK: - the tile and the words

/// The coloured tile with a button's symbol, or its spinner while the command waits.
private struct ButtonTile<Icon: View>: View {
  @ScaledMetric(relativeTo: .callout) private var scale: CGFloat = 1
  let tone: Tone
  let side: CGFloat
  let enabled: Bool
  let waiting: Bool
  @ViewBuilder let icon: Icon

  var body: some View {
    let size = side * min(max(scale, 1), Tokens.Buttons.tileGrowth)
    let shape = RoundedRectangle(cornerRadius: size * Tokens.Buttons.tileCornerShare, style: .continuous)
    let color = Color(tone.tileSwatch)
    let top = color.mix(with: Palette.sheen, by: Tokens.Buttons.tileLight, in: .device)
    ZStack {
      if waiting {
        Spinner(color: tone.tileGlyph, side: size * Tokens.Buttons.tileSpinnerShare)
      } else {
        icon.font(Tokens.Buttons.tileGlyph(side: size))
          .environment(\.tileDrawingSide, size * Tokens.Buttons.tileDrawingShare)
      }
    }
    .foregroundStyle(enabled ? tone.tileGlyph : Palette.surface)
    .frame(width: size, height: size)
    .background {
      if enabled {
        shape.fill(LinearGradient(colors: [top, color], startPoint: .top, endPoint: .bottom))
      } else {
        shape.fill(Palette.textTertiary.opacity(Tokens.Buttons.tileOff))
      }
    }
    .overlay {
      shape.strokeBorder(LinearGradient(colors: [Palette.sheen.opacity(Tokens.Buttons.tileRim), .clear],
        startPoint: .top, endPoint: .center), lineWidth: Tokens.Stroke.hairline)
    }
  }
}

/// A `DesignGlyph` on a button's tile, at the size of the tile it stands on.
struct TileDrawing: View {
  @Environment(\.tileDrawingSide) private var side
  let glyph: DesignGlyph

  var body: some View { DesignGlyphView(glyph, side: side) }
}

extension EnvironmentValues {
  /// Set by `ButtonTile`: the side of a drawing on it, in points.
  @Entry var tileDrawingSide = Tokens.Buttons.tile * Tokens.Buttons.tileDrawingShare
}

/// The second line of a button.
struct ButtonLine {
  let text: Text
  let refused: Bool

  /// How to press it, what it waits for, or why it is off.
  static func plain(_ text: Text) -> ButtonLine { ButtonLine(text: text, refused: false) }
  /// Why the last press was not carried out.
  static func refused(_ text: Text) -> ButtonLine { ButtonLine(text: text, refused: true) }
}

/// A button's words: on glass the tile (`tone`) before them, on a solid fill the bare symbol; the
/// title, wrapping rather than cut, and its second line (after the title in a small button).
struct ButtonWords<Icon: View, Title: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  @ButtonSizes private var sizes
  let look: ButtonLook
  /// The tile's colour now: the command's, green once done, amber after a refusal.
  var tone: Tone = .neutral
  var small = false
  var enabled = true
  /// The command is on its way: a spinner in the symbol's place.
  var waiting = false
  /// A hold runs under the words: the second line is as strong as the title.
  var held = false
  var line: ButtonLine?
  @ViewBuilder let icon: Icon
  @ViewBuilder let title: Title

  var body: some View {
    let size = sizes(small)
    HStack(spacing: size.gap) {
      symbol(size).accessibilityHidden(true)
      let inline = small && !typeSize.isAccessibilitySize
      let layout = inline
        ? AnyLayout(HStackLayout(spacing: size.gap))
        : AnyLayout(VStackLayout(alignment: look.isGlass ? .leading : .center, spacing: Tokens.Buttons.titleGap))
      layout {
        title.fixedSize(horizontal: false, vertical: true)
        if let line { second(line, inline: inline) }
      }
    }
  }

  @ViewBuilder private func symbol(_ size: ButtonSize) -> some View {
    if look.isGlass {
      ButtonTile(tone: tone, side: size.tile, enabled: enabled, waiting: waiting) { icon }
        // The button pads its words; the tile stands closer to the edge.
        .padding(.leading, size.inset - size.side)
    } else if waiting {
      Spinner(color: look.ink)
    } else {
      icon
    }
  }

  @ViewBuilder private func second(_ line: ButtonLine, inline: Bool) -> some View {
    let words = line.text
      .font(Tokens.Buttons.detail)
      .foregroundStyle(line.refused ? Palette.warningText : held || !look.isGlass ? look.ink : Palette.textTertiary)
      .contentTransition(.opacity)
    if inline {
      words.fixedSize()
    } else {
      // A long cause wraps under the title and never widens the button.
      words.fixedSize(horizontal: false, vertical: true)
        .frame(idealWidth: Tokens.Buttons.lineIdeal, maxWidth: .infinity, alignment: look.isGlass ? .leading : .center)
    }
  }
}

/// A `Label` on the shared face: its icon in the tile, its title; `inFlight` in their place while
/// the command is on its way.
struct ButtonLabelStyle: LabelStyle {
  let look: ButtonLook
  var tone: Tone = .neutral
  var small = false
  var enabled = true
  var inFlight: Text?
  var line: ButtonLine?

  func makeBody(configuration: Configuration) -> some View {
    ButtonWords(look: look, tone: tone, small: small, enabled: enabled, waiting: inFlight != nil, line: line) {
      configuration.icon
    } title: {
      if let inFlight { inFlight } else { configuration.title }
    }
  }
}
