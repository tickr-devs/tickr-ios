import SwiftUI

/// The two ways a card leads somewhere else, as on the Controls board: a light-blue capsule in
/// the card's header (`HeaderLink`: Details, Lab, Open chart, Review) and a full-width row along
/// the card's bottom edge (`CardFooterLink`: Show all). Both end only in the disclosure chevron
/// (chevron only, no arrow).

/// A card header's link: a capsule in its tone (`info` unless the card asks for another) holding an
/// optional leading symbol, the title and the chevron. `Size.headerLink` tall; on iOS its touch
/// target is at least `Size.touchTarget`. The title wraps rather than being cut. One that `endsCard`
/// stands in the card's last line: it is laid out as tall as it is drawn and its touch target reaches
/// past it, so the card keeps its own padding under it. A link that
/// pushes a screen is a `NavigationLink` with a `HeaderLinkLabel`, styled `.headerLink()`.
public struct HeaderLink: View {
  let label: HeaderLinkLabel
  let tone: Tone
  let endsCard: Bool
  let action: () -> Void

  public init(
    _ title: LocalizedStringResource, systemImage: String? = nil, tone: Tone = .info, endsCard: Bool = false,
    action: @escaping () -> Void
  ) {
    self.label = HeaderLinkLabel(title, systemImage: systemImage)
    self.tone = tone
    self.endsCard = endsCard
    self.action = action
  }

  public var body: some View {
    Button(action: action) { label }
      .buttonStyle(.headerLink(tone, endsCard: endsCard))
  }
}

/// What a header link says: the optional symbol, the title (wrapping, never cut) and the chevron,
/// in `Typography.link`. The face of a `HeaderLink`, or of a `NavigationLink` styled `.headerLink()`.
public struct HeaderLinkLabel: View {
  let title: Text
  let systemImage: String?

  public init(_ title: LocalizedStringResource, systemImage: String? = nil) {
    self.title = Text(title)
    self.systemImage = systemImage
  }

  public var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      if let systemImage {
        Image(systemName: systemImage).accessibilityHidden(true)
      }
      title
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
      Chevron()
    }
    .font(Tokens.Typography.link)
  }
}

/// The look of a header link: the tinted capsule, darker under the pointer, pressed in while held.
public struct HeaderLinkStyle: ButtonStyle {
  let tone: Tone
  /// The link is in its card's last line (`HeaderLink`).
  let endsCard: Bool
  @State private var hovered = false

  public init(_ tone: Tone = .info, endsCard: Bool = false) {
    self.tone = tone
    self.endsCard = endsCard
  }

  public func makeBody(configuration: Configuration) -> some View {
    let shape = Capsule()
    configuration.label
      .foregroundStyle(tone.text)
      .padding(.leading, Tokens.Space.s + Tokens.Space.xxs)
      .padding(.trailing, Tokens.Space.s)
      .padding(.vertical, Tokens.Space.xxs)
      .frame(minHeight: Tokens.Size.headerLink)
      .background(tone.fill.opacity(hovered ? Tokens.Opacity.linkHover : Tokens.Opacity.wash), in: shape)
      .overlay(shape.strokeBorder(tone.fill.opacity(Tokens.Opacity.linkOutline), lineWidth: Tokens.Stroke.thin))
      .modifier(LinkTouch(endsCard: endsCard))
      .scaleEffect(configuration.isPressed ? Tokens.Motion.pressScale : 1)
      .onHover { hovered = $0 }
      .animation(Tokens.Motion.quick, value: hovered)
      .animation(Tokens.Motion.quick, value: configuration.isPressed)
  }
}

/// A header link's tap area: part of the layout, or past the drawing in a card's last line.
private struct LinkTouch: ViewModifier {
  let endsCard: Bool

  func body(content: Content) -> some View {
    if endsCard { content.contentShape(Rectangle()).touchReach() } else { content.touchTarget() }
  }
}

public extension ButtonStyle where Self == HeaderLinkStyle {
  /// `.buttonStyle(.headerLink())`: a header link's capsule (`HeaderLink`), for a `NavigationLink`.
  static func headerLink(_ tone: Tone = .info, endsCard: Bool = false) -> HeaderLinkStyle {
    HeaderLinkStyle(tone, endsCard: endsCard)
  }
}

/// A card's footer link ("Show all", "Details", "More balances"): the last row of the card, across
/// its whole width under a hairline: the title and a count capsule on the left, an optional hint
/// ("closest 3 of 7") or summary ("2 · +$3.55") and a round chevron chip on the right. The whole
/// row is one button, `Size.footerLink` tall (on iOS the touch target, `Size.touchTarget`);
/// VoiceOver reads its title, count and hint as one. Under the pointer the row tints and the chip
/// moves on a little. Place it last in a card padded by `Space.l` (every card is): it reaches the
/// card's edges. It always opens something else (a popover or a sheet, `FooterDetail`,
/// `CappedList`), never grows the card in place.
public struct CardFooterLink: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.isEnabled) private var enabled
  let title: Text
  let count: Int?
  let hint: Text?
  let hintColor: Color
  let action: () -> Void

  public init(
    _ title: LocalizedStringResource, count: Int? = nil, hint: LocalizedStringResource? = nil,
    action: @escaping () -> Void
  ) {
    self.title = Text(title)
    self.count = count
    self.hint = hint.map { Text($0) }
    self.hintColor = Palette.textQuaternary
    self.action = action
  }

  /// `summary`: data the bot sent, shown as it is ("2 · +$3.55"), in `summaryColor`.
  public init(
    _ title: LocalizedStringResource, count: Int? = nil, summary: String?,
    summaryColor: Color = Palette.textQuaternary, action: @escaping () -> Void
  ) {
    self.title = Text(title)
    self.count = count
    self.hint = summary.map { Text(verbatim: $0) }
    self.hintColor = summaryColor
    self.action = action
  }

  public var body: some View {
    Button(action: action) {
      HStack(spacing: Tokens.Space.s) {
        // At accessibility text sizes the summary goes under the title, so neither is squeezed to
        // a column that breaks inside words.
        if typeSize.isAccessibilitySize {
          VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            HStack(spacing: Tokens.Space.s) {
              titleText
              countChip
            }
            hintText(.leading)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        } else if hint == nil {
          titleText
          countChip
          Spacer(minLength: Tokens.Space.s)
        } else {
          // Title and hint side by side while both fit on one line each; otherwise the hint goes
          // under the title, so a narrow row never breaks the title inside a word.
          ViewThatFits(in: .horizontal) {
            HStack(spacing: Tokens.Space.s) {
              titleText.fixedSize()
              countChip
              Spacer(minLength: Tokens.Space.s)
              hintText(.trailing).fixedSize()
            }
            VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
              HStack(spacing: Tokens.Space.s) {
                titleText
                countChip
              }
              hintText(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
        FooterChevronChip().opacity(dimmed)
      }
    }
    .buttonStyle(CardFooterLinkStyle())
  }

  /// A disabled row dims its title, count and chip; its hint, already quiet, says why and stays
  /// as it is, so it can still be read.
  private var dimmed: Double { enabled ? 1 : Tokens.Opacity.disabledLink }

  private var titleText: some View {
    title
      .font(Tokens.Typography.footerLink)
      .foregroundStyle(Palette.textPrimary)
      .multilineTextAlignment(.leading)
      .fixedSize(horizontal: false, vertical: true)
      .opacity(dimmed)
  }

  @ViewBuilder private var countChip: some View {
    if let count {
      Text(count, format: .number)
        .font(Tokens.Typography.annotationBold)
        .foregroundStyle(Palette.textTertiary)
        .padding(.horizontal, Tokens.Space.s - Tokens.Space.xxs / 2)
        .padding(.vertical, Tokens.Space.xxs)
        .background(Palette.surfaceSunken, in: Capsule())
        .overlay(Capsule().strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin))
        .fixedSize()
        .opacity(dimmed)
    }
  }

  @ViewBuilder private func hintText(_ alignment: TextAlignment) -> some View {
    if let hint {
      hint
        .font(Tokens.Typography.annotation)
        .foregroundStyle(hintColor)
        .multilineTextAlignment(alignment)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  /// The row's least height on this platform (`Size.footerLink`).
  public static var rowHeight: CGFloat { Tokens.Size.footerLink }
}

/// The round chip at the end of a footer link, holding the chevron in `infoText`; also the end of
/// any row that opens something (the funnel line, the day picker's rows).
public struct FooterChevronChip: View {
  @Environment(\.footerLinkHovered) private var hovered

  public init() {}

  public var body: some View {
    Chevron()
      .foregroundStyle(Palette.infoText)
      .frame(width: Tokens.Size.footerChip, height: Tokens.Size.footerChip)
      .background(Palette.info.opacity(Tokens.Opacity.tint), in: Circle())
      .offset(x: hovered ? Tokens.Motion.linkNudge : 0)
  }
}

extension EnvironmentValues {
  /// Whether the pointer is over the footer link around this view (`CardFooterLinkStyle`).
  @Entry var footerLinkHovered = false
  /// A footer link in the middle of a card (a capped list above another section, `CappedList`):
  /// it reaches the card's sides but not its bottom edge.
  @Entry var footerLinkInline = false
}

extension View {
  /// A footer link with another one under it: it reaches the card's sides but not its bottom
  /// edge, so the rows stack under their own hairlines instead of overlapping.
  public func footerLinkInline(_ inline: Bool = true) -> some View {
    environment(\.footerLinkInline, inline)
  }
}

/// The look of `CardFooterLink`: the row reaching the card's edges under a hairline, tinted under
/// the pointer, pressed in a little while held.
struct CardFooterLinkStyle: ButtonStyle {
  /// The card's corner radius, which the tint follows along the bottom edge.
  static let cardRadius = Tokens.Radius.card
  @State private var hovered = false
  @Environment(\.footerLinkInline) private var inline
  @Environment(\.isEnabled) private var enabled

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .environment(\.footerLinkHovered, hovered && enabled)
      // The card's own inset on both sides: the chip lines up with the content's trailing edge.
      .padding(.horizontal, Tokens.Space.l)
      .padding(.vertical, Tokens.Space.xs)
      .frame(maxWidth: .infinity, minHeight: Tokens.Size.footerLink, alignment: .leading)
      .background(
        Palette.info.opacity(hovered && enabled ? Tokens.Opacity.rowHover : 0),
        in: UnevenRoundedRectangle(bottomLeadingRadius: inline ? 0 : Self.cardRadius,
          bottomTrailingRadius: inline ? 0 : Self.cardRadius))
      .overlay(alignment: .top) {
        Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin)
      }
      .contentShape(Rectangle())
      // The card's padding: the row reaches its edges, as on the board.
      .padding(.horizontal, -Tokens.Space.l)
      .padding(.bottom, inline ? 0 : -Tokens.Space.l)
      .scaleEffect(configuration.isPressed ? Tokens.Motion.rowPressScale : 1)
      .onHover { hovered = $0 }
      .animation(Tokens.Motion.quick, value: hovered)
      .animation(Tokens.Motion.quick, value: configuration.isPressed)
  }
}

/// A card's title row: the label on the left and a control on the right (an info button, a
/// header link), laid out by `CardHeaderLayout` so every card's title keeps the card's own inset
/// from its top edge whatever control it carries.
public struct CardTitleRow<Trailing: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let label: CardLabel
  let reach: CGFloat
  let trailing: Trailing

  /// `reach`: the card's spacing under the row (`CardHeaderLayout`).
  public init(_ title: LocalizedStringResource, reach: CGFloat = Tokens.Space.s, @ViewBuilder trailing: () -> Trailing) {
    self.label = CardLabel(title)
    self.reach = reach
    self.trailing = trailing()
  }

  /// Text that is already localized or is data (a symbol). Prefer the localized initializer.
  @_disfavoredOverload
  public init(_ text: String, reach: CGFloat = Tokens.Space.s, @ViewBuilder trailing: () -> Trailing) {
    self.label = CardLabel(text)
    self.reach = reach
    self.trailing = trailing()
  }

  public var body: some View {
    // From XXL the control stands under the title: beside it, the title's half of the row is
    // too narrow at those sizes and long words (Spanish OPERACIONES) break inside.
    if typeSize.stacksRows {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        label
        trailing
      }
    } else {
      CardHeaderLayout(reach: reach) {
        label
        trailing
      }
    }
  }
}

extension DynamicTypeSize {
  /// Rows of several parts (a symbol, figures, a tag) stack their parts from XXL up, so words and
  /// figures stay whole instead of breaking letter by letter (longer Spanish names need it from XXL).
  public var stacksRows: Bool { self >= .xxLarge }
}
