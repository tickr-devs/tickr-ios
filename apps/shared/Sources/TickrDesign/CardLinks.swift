import SwiftUI

/// The two ways a card leads somewhere else, as on the Controls board: a light-blue capsule in
/// the card's header (`HeaderLink`: Details, Lab, Open chart, Review) and a full-width row along
/// the card's bottom edge (`CardFooterLink`: Show all). Both end only in the disclosure chevron
/// (chevron only, no arrow).

/// A card header's link: a capsule in its tone (`info` unless the card asks for another) holding an
/// optional leading symbol, the title and the chevron. `Size.headerLink` tall; on iOS its touch
/// target is at least `Size.touchTarget`. The title wraps rather than being cut. A link that
/// pushes a screen is a `NavigationLink` with a `HeaderLinkLabel`, styled `.headerLink()`.
public struct HeaderLink: View {
  let label: HeaderLinkLabel
  let tone: Tone
  let action: () -> Void

  public init(
    _ title: LocalizedStringResource, systemImage: String? = nil, tone: Tone = .info, action: @escaping () -> Void
  ) {
    self.label = HeaderLinkLabel(title, systemImage: systemImage)
    self.tone = tone
    self.action = action
  }

  public var body: some View {
    Button(action: action) { label }
      .buttonStyle(.headerLink(tone))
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
  @State private var hovered = false

  public init(_ tone: Tone = .info) {
    self.tone = tone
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
      .touchTarget()
      .scaleEffect(configuration.isPressed ? Tokens.Motion.pressScale : 1)
      .onHover { hovered = $0 }
      .animation(Tokens.Motion.quick, value: hovered)
      .animation(Tokens.Motion.quick, value: configuration.isPressed)
  }
}

public extension ButtonStyle where Self == HeaderLinkStyle {
  /// `.buttonStyle(.headerLink())`: a header link's capsule (`HeaderLink`), for a `NavigationLink`.
  static func headerLink(_ tone: Tone = .info) -> HeaderLinkStyle {
    HeaderLinkStyle(tone)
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
        } else {
          titleText
          countChip
          Spacer(minLength: Tokens.Space.s)
          hintText(.trailing)
        }
        FooterChevronChip()
      }
    }
    .buttonStyle(CardFooterLinkStyle())
  }

  private var titleText: some View {
    title
      .font(Tokens.Typography.footerLink)
      .foregroundStyle(Palette.textPrimary)
      .multilineTextAlignment(.leading)
      .fixedSize(horizontal: false, vertical: true)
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

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .environment(\.footerLinkHovered, hovered)
      // The card's own inset on both sides: the chip lines up with the content's trailing edge.
      .padding(.horizontal, Tokens.Space.l)
      .padding(.vertical, Tokens.Space.xs)
      .frame(maxWidth: .infinity, minHeight: Tokens.Size.footerLink, alignment: .leading)
      .background(
        Palette.info.opacity(hovered ? Tokens.Opacity.rowHover : 0),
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

/// A card's header: a title (first subview) and at most one control (second), the control
/// centred on the title, at the row's trailing edge or `beside` the title. The title starts at
/// the top, so it keeps the card's inset from the card's top edge however tall the control is.
/// What the control reaches above the title lies in the card's padding; below, it may reach into
/// the card's spacing under the row (`reach`, the stack's own spacing), and what it reaches past
/// that counts in the row's height, so the content never sits under its touch target.
/// Beside the title the control keeps its ideal width and the title takes the rest, wrapping,
/// never cut. A control wider than half the row (a long state, a long Spanish tag) that does not
/// fit whole beside the whole title goes under the title instead, at the leading edge: squeezed
/// beside it, both broke their words letter by letter ("PASSE D", "EN-TORN O").
/// A control marked `cardControlYields()` (a line of facts, not a button) goes under the title
/// whenever it does not fit whole beside it, so it never squeezes the title.
/// Several controls (a note's icon and a state) stand in one row, as one control.
public struct CardHeaderLayout: Layout {
  let spacing: CGFloat
  let beside: Bool
  let reach: CGFloat

  public init(spacing: CGFloat = Tokens.Space.s, beside: Bool = false, reach: CGFloat = Tokens.Space.s) {
    self.spacing = spacing
    self.beside = beside
    self.reach = reach
  }

  private struct Sizes {
    var title: CGSize
    var control: CGSize
    var titleWidth: CGFloat?
    var controlWidth: CGFloat?
    /// The control stands under the title rather than beside it.
    var under = false
  }

  /// Whether a control of ideal width `controlIdeal` goes under a title of ideal width
  /// `titleIdeal` in a row `width` wide: when the two do not fit whole side by side and the
  /// control is wider than half the row or `yields` (`cardControlYields()`).
  public static func controlGoesUnder(
    width: CGFloat, titleIdeal: CGFloat, controlIdeal: CGFloat, spacing: CGFloat, yields: Bool = false
  ) -> Bool {
    (yields || controlIdeal > width / 2) && titleIdeal + spacing + controlIdeal > width
  }

  private func sizes(_ width: CGFloat?, _ subviews: Subviews) -> Sizes {
    guard subviews.count > 1 else {
      return Sizes(title: subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)) ?? .zero,
        control: .zero, titleWidth: width, controlWidth: nil)
    }
    let ideal = controls(nil, subviews)
    let titleIdeal = subviews[0].sizeThatFits(.unspecified).width
    if let width, Self.controlGoesUnder(
      width: width, titleIdeal: titleIdeal, controlIdeal: ideal.width, spacing: spacing,
      yields: subviews.dropFirst().contains { $0[CardControlYields.self] }) {
      let control = controls(width, subviews)
      let title = subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
      return Sizes(title: title, control: control, titleWidth: width, controlWidth: width, under: true)
    }
    let controlWidth = ideal.width
    let control = controls(controlWidth, subviews)
    let titleWidth = width.map { max($0 - control.width - spacing, 0) }
    let title = subviews[0].sizeThatFits(ProposedViewSize(width: titleWidth, height: nil))
    return Sizes(title: title, control: control, titleWidth: titleWidth, controlWidth: controlWidth)
  }

  /// What each control is offered in a row `width` wide: its ideal width, and the last one what the
  /// others leave.
  private func offers(_ width: CGFloat?, _ subviews: Subviews) -> [CGFloat?] {
    let others = subviews.dropFirst().dropLast().map { $0.sizeThatFits(.unspecified).width }
    let taken = others.reduce(0) { $0 + $1 + spacing }
    return others + [width.map { max($0 - taken, 0) }]
  }

  /// The size of the controls' row in `width`; nil: their ideal size.
  private func controls(_ width: CGFloat?, _ subviews: Subviews) -> CGSize {
    let sizes = zip(subviews.dropFirst(), offers(width, subviews)).map { control, offer in
      control.sizeThatFits(ProposedViewSize(width: offer, height: nil))
    }
    return CGSize(width: sizes.map(\.width).reduce(0, +) + spacing * CGFloat(max(sizes.count - 1, 0)),
      height: sizes.map(\.height).max() ?? 0)
  }

  private func place(_ subviews: Subviews, at origin: CGPoint, width: CGFloat?, height: CGFloat) {
    var x = origin.x
    for (control, offer) in zip(subviews.dropFirst(), offers(width, subviews)) {
      let proposal = ProposedViewSize(width: offer, height: nil)
      let size = control.sizeThatFits(proposal)
      control.place(at: CGPoint(x: x, y: origin.y + (height - size.height) / 2), proposal: proposal)
      x += size.width + spacing
    }
  }

  public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let s = sizes(proposal.width, subviews)
    if s.under {
      return CGSize(width: proposal.width ?? max(s.title.width, s.control.width),
        height: s.title.height + spacing + s.control.height)
    }
    let below = (s.title.height + s.control.height) / 2
    let gap = s.control.width > 0 ? spacing : 0
    return CGSize(width: proposal.width ?? s.title.width + gap + s.control.width,
      height: max(s.title.height, below - reach))
  }

  public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let s = sizes(bounds.width, subviews)
    subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: s.titleWidth, height: nil))
    guard subviews.count > 1 else { return }
    if s.under {
      place(subviews, at: CGPoint(x: bounds.minX, y: bounds.minY + s.title.height + spacing),
        width: s.controlWidth, height: s.control.height)
      return
    }
    let x = beside ? bounds.minX + s.title.width + spacing : bounds.maxX - s.control.width
    let y = bounds.minY + (s.title.height - s.control.height) / 2
    place(subviews, at: CGPoint(x: x, y: y), width: s.controlWidth, height: s.control.height)
  }
}
