import SwiftUI

// MARK: - buttons

/// The apps' text button, on the shared `ButtonFace` (mockup board ButtonLib). `primary` is the one
/// main action of a view (solid in the accent), `secondary` the second choice (clear glass, a grey
/// tile when it has a symbol), `destructive` an action that closes positions or stops the bot (a red
/// tile: give it a `Label`), `success` a primary whose action has just worked ("Connected", board
/// ConnState: green, for the moment before it leaves), `ghost` a quiet action in the accent colour,
/// `link` a card link in a small blue capsule whose title ends in "›" (`Chevron`). A `secondary`
/// button given `role: .destructive` draws as `destructive`. Bot commands are action cards
/// (`ActionCard`), not these.
public struct ActionButtonStyle: ButtonStyle {
  public enum Kind: Sendable, Hashable, CaseIterable {
    case primary, secondary, ghost, link, destructive, success
  }

  public enum Size: Sendable, Hashable, CaseIterable {
    /// Inline in a row or a card header.
    case compact
    /// A panel's one main action, between compact and regular (the menu-bar panel's Open Tickr.bot).
    case medium
    /// The default.
    case regular
    /// Full-width actions of a sheet or a panel on the phone: at least a touch target tall.
    case large
  }

  let kind: Kind
  let size: Size
  /// Colours a secondary button's symbol tile: grey unless the symbol carries a meaning of its own.
  let tone: Tone

  public init(_ kind: Kind = .secondary, size: Size = .regular, tone: Tone = .neutral) {
    self.kind = kind
    self.size = size
    self.tone = tone
  }

  public func makeBody(configuration: Configuration) -> some View {
    let drawn: Kind = configuration.role == .destructive && kind == .secondary ? .destructive : kind
    ActionButtonBody(configuration: configuration, kind: drawn, size: size, tone: tone)
  }
}

private struct ActionButtonBody: View {
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.commandInFlight) private var inFlight
  @State private var hovered = false
  let configuration: ButtonStyleConfiguration
  let kind: ActionButtonStyle.Kind
  let size: ActionButtonStyle.Size
  let tone: Tone

  var body: some View {
    drawn
      .touchReach()
      .inFlightBehaviour(inFlight)
  }

  @ViewBuilder private var drawn: some View {
    if let look {
      label(spinner: look.ink, look: look)
        .font(small ? Tokens.Typography.buttonCompact : Tokens.Buttons.title)
        .modifier(ButtonFace(look: look, pressed: configuration.isPressed, enabled: enabled,
          answers: inFlight == nil, small: size == .compact))
    } else {
      quiet
    }
  }

  /// A ghost button and a card link: words in their colour, on a wash only while lit (the link's
  /// capsule always has one).
  private var quiet: some View {
    let link = kind == .link
    let color = link ? Palette.infoText : Palette.accentText
    let shape = RoundedRectangle(cornerRadius: link ? Tokens.Buttons.linkHeight / 2 : Tokens.Buttons.quietRadius,
      style: .continuous)
    return label(spinner: color)
      .font(link ? Tokens.Buttons.link : small ? Tokens.Typography.buttonCompact : Tokens.Buttons.title)
      .foregroundStyle(color)
      .padding(.horizontal, Tokens.Buttons.smallSide)
      .padding(.vertical, link ? 0 : Tokens.Space.xs)
      .frame(minHeight: quietHeight)
      .background { shape.fill(quietFill) }
      .contentShape(shape)
      .opacity(enabled ? 1 : Tokens.Buttons.disabledOpacity)
      .animation(Tokens.Motion.quick, value: configuration.isPressed)
      .animation(Tokens.Motion.quick, value: hovered)
      .onHover { hovered = $0 }
  }

  /// In flight a button is off but drawn as on: the spinner in it says why nothing answers.
  private var enabled: Bool { isEnabled || inFlight != nil }
  private var active: Bool { enabled && (hovered || configuration.isPressed) }
  private var small: Bool { size == .compact || size == .medium }

  /// How a filled kind is filled; nil for the quiet ones.
  private var look: ButtonLook? {
    switch kind {
    case .primary: .solid(fill: Palette.accentFill, ink: Palette.onAccent)
    case .success: .solid(fill: Palette.profit, ink: Palette.onAccent)
    case .secondary: .glass(tone)
    case .destructive: .glass(.loss)
    case .ghost, .link: nil
    }
  }

  private var quietFill: Color {
    if kind == .link {
      return Palette.info.opacity(active ? Tokens.Buttons.linkWashActive : Tokens.Buttons.linkWash)
    }
    return active ? Palette.accent.opacity(Tokens.Opacity.wash) : .clear
  }

  private var quietHeight: CGFloat? {
    if kind == .link { return Tokens.Buttons.linkHeight }
    return size == .large ? Tokens.Size.touchTarget : nil
  }

  /// The button's label; in flight the spinner and the in-progress words in its place, whatever
  /// the label was (a `Label` or a title alone), the button keeping at least the label's size.
  @ViewBuilder private func label(spinner: Color, look: ButtonLook? = nil) -> some View {
    if let look, case .glass(let tone) = look, inFlight == nil {
      configuration.label
        .labelStyle(ButtonLabelStyle(look: look, tone: tone, small: size == .compact, enabled: enabled))
    } else if let inFlight {
      ZStack {
        configuration.label.labelStyle(ControlLabelStyle()).hidden()
        HStack(spacing: Tokens.Space.xs) {
          Spinner(color: spinner)
          inFlight
        }
      }
    } else {
      configuration.label.labelStyle(ControlLabelStyle())
    }
  }
}

/// The apps' one chip, as the boards' shared spec draws it (`.u-chip`): `chipTitle` (13 pt bold
/// mono) in `textSecondary` on `surfaceSunken` with a `separatorStrong` hairline, `Radius.chip`
/// (6 pt) corners, `Space.xs` × `Space.s` padding; the chosen one in `textPrimary`, outlined in its
/// tone and washed with it (`Opacity.wash`). `small` is `.u-chip.sm` (a symbol's sources):
/// `chipSmallTitle` (11 pt), `Space.xxs` × `ChipFace.smallSide` padding. Every chip of both apps
/// draws this face: a choice button (`.buttonStyle(.chip(selected:))`), an on/off chip
/// (`.toggleStyle(.chip)`), a menu's label (`.chipFace(selected:)`) and a chip showing data
/// (`.chipFace(selected: false, small: true)`). On iOS a regular chip is at least `minHeight`
/// (32 pt) tall and answers taps over `Size.touchTarget` (`touchTarget()`).
///
/// Under the Mac's pointer an enabled regular chip lights its outline in its full tone
/// (`.u-chip:hover`), its words in `textPrimary`; the fill and size stay, so the chosen chip (the
/// same outline plus the tone's wash) still reads apart and nothing moves (a
/// softer outline did not read as lit). A small chip shows data and does not answer the pointer.
public struct ChipFace: ViewModifier {
  @Environment(\.isEnabled) private var enabled
  @State private var hovered = false
  let selected: Bool
  let tone: Tone
  let small: Bool
  /// A dashed outline: a chip for something not yet held (a working entry beside the positions).
  let dashed: Bool

  /// Side padding of a small chip, in points (`.u-chip.sm`).
  public static let smallSide: CGFloat = 6
  #if os(iOS)
  /// Least drawn height of a regular chip on iOS, in points (`.u-chip.ios`).
  public static let minHeight: CGFloat = 32
  #else
  /// Least drawn height of a regular chip on the Mac: its content's.
  public static let minHeight: CGFloat = 0
  #endif

  public init(selected: Bool, tone: Tone = .info, small: Bool = false, dashed: Bool = false) {
    self.selected = selected
    self.tone = tone
    self.small = small
    self.dashed = dashed
  }

  /// Under the pointer: only a regular, enabled chip answers it.
  private var lit: Bool { hovered && enabled && !small }

  private var outline: Color {
    selected || lit ? tone.fill : Palette.separatorStrong
  }

  @ViewBuilder public func body(content: Content) -> some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.chip, style: .continuous)
    let face = content
      .labelStyle(ControlLabelStyle())
      .font(small ? Tokens.Typography.chipSmallTitle : Tokens.Typography.chipTitle)
      .foregroundStyle(selected || lit ? Palette.textPrimary : Palette.textSecondary)
      .padding(.horizontal, small ? Self.smallSide : Tokens.Space.s)
      .padding(.vertical, small ? Tokens.Space.xxs : Tokens.Space.xs)
      .frame(minHeight: small ? nil : Self.minHeight)
      .background(selected ? tone.fill.opacity(Tokens.Opacity.wash) : Palette.surfaceSunken, in: shape)
      .overlay(shape.strokeBorder(outline,
        style: StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: dashed ? Tokens.Stroke.dashFine : [])))
      .animation(Tokens.Motion.quick, value: selected)
      .animation(Tokens.Motion.quick, value: lit)
      .onHover { hovered = $0 }
    if small {
      face
    } else {
      face.touchTarget()
    }
  }
}

public extension View {
  /// The chip's face on a label that is not a chip button itself (a `Menu`'s label), or on data
  /// shown as a chip (`small`: a symbol's sources).
  func chipFace(selected: Bool, tone: Tone = .info, small: Bool = false) -> some View {
    modifier(ChipFace(selected: selected, tone: tone, small: small))
  }
}

/// A selectable chip: one of a few choices shown side by side (a position's tab, a range, an
/// interval). The `ChipFace` (which lights under the pointer), pressed.
public struct ChipButtonStyle: ButtonStyle {
  @Environment(\.isEnabled) private var enabled
  let selected: Bool
  let tone: Tone
  let dashed: Bool

  public init(selected: Bool, tone: Tone = .info, dashed: Bool = false) {
    self.selected = selected
    self.tone = tone
    self.dashed = dashed
  }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .modifier(ChipFace(selected: selected, tone: tone, dashed: dashed))
      .opacity(enabled ? 1 : Tokens.Opacity.faint)
      .scaleEffect(configuration.isPressed ? Tokens.Motion.pressScale : 1)
      .animation(Tokens.Motion.quick, value: configuration.isPressed)
      .accessibilityAddTraits(selected ? .isSelected : [])
  }
}

/// An on/off chip (a chart study, the trade marks), uppercase: on is the chosen `ChipFace`, off
/// the plain one, so an on/off chip looks like every other chip.
public struct ChipToggleStyle: ToggleStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      configuration.label.textCase(.uppercase)
    }
    .buttonStyle(ChipButtonStyle(selected: configuration.isOn))
  }
}

public extension ToggleStyle where Self == ChipToggleStyle {
  /// `.toggleStyle(.chip)`.
  static var chip: ChipToggleStyle { ChipToggleStyle() }
}

public extension ButtonStyle where Self == ActionButtonStyle {
  /// `.buttonStyle(.action(.primary))`, `.buttonStyle(.action(.ghost, size: .compact))`.
  static func action(
    _ kind: ActionButtonStyle.Kind = .secondary, size: ActionButtonStyle.Size = .regular, tone: Tone = .neutral
  ) -> ActionButtonStyle {
    ActionButtonStyle(kind, size: size, tone: tone)
  }
}

public extension ButtonStyle where Self == ChipButtonStyle {
  /// `.buttonStyle(.chip(selected: isShown))`; `dashed` for a working entry's chip.
  static func chip(selected: Bool, tone: Tone = .info, dashed: Bool = false) -> ChipButtonStyle {
    ChipButtonStyle(selected: selected, tone: tone, dashed: dashed)
  }
}

/// A `Label` inside the apps' controls: the symbol close to its title.
public struct ControlLabelStyle: LabelStyle {
  public init() {}

  public func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: Tokens.Space.xs) {
      configuration.icon
      configuration.title
    }
  }
}

extension View {
  /// A command button in flight: a second click or tap does nothing, and VoiceOver reads the
  /// in-progress words as the button's name, updating as they change.
  @ViewBuilder func inFlightBehaviour(_ inFlight: Text?) -> some View {
    if let inFlight {
      self
        .allowsHitTesting(false)
        .accessibilityLabel(inFlight)
        .accessibilityAddTraits(.updatesFrequently)
    } else {
      self
    }
  }
}

/// A trailing chevron after a ghost button's title: "Open chart ›".
public struct Chevron: View {
  public init() {}

  public var body: some View {
    Image(systemName: Symbols.next)
      .font(Tokens.Typography.chevron)
      .accessibilityHidden(true)
  }
}
