import SwiftUI
import TickrKit

// A tour tip and the tour's bar of round buttons pinned at the bottom (TourHost.swift; mockup
// boards PTipCtl and PTourBar): ✕ held to end the tour, the progress dots over "4 of 12",
// ‹ Back and › Next.

/// One tip, in the system's tip style: its title and sentence, the sentence's strong words in the
/// warning colour (the first tip's: the tour shows an example day). Its controls are the bar's
/// (`TourBar`).
struct TourTip: View {
  let step: TourStep
  /// The Mac's screens (on the Mac or an iPad): their own words where the iPhone's differ.
  let regular: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Text(step.title(regular: regular))
        .font(Tokens.Typography.headline)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      if let message = step.message(regular: regular) {
        Text(Self.marked(message))
          .font(Tokens.Typography.subheadline)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous))
    .overlay {
      RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous)
        .strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin)
    }
    .shadow(color: Palette.scrim.opacity(Tokens.Tour.shadowOpacity), radius: Tokens.Tour.shadowRadius,
      y: Tokens.Tour.shadowDrop)
    .accessibilityElement(children: .contain)
  }

  /// `message` with its strong words (Markdown `**…**`) semibold in the warning colour.
  static func marked(_ message: LocalizedStringResource) -> AttributedString {
    var text = AttributedString(localized: message)
    for run in text.runs where run.inlinePresentationIntent?.contains(.stronglyEmphasized) == true {
      text[run.range].foregroundColor = Palette.warningText
      text[run.range].font = Tokens.Typography.subheadlineStrong
    }
    return text
  }
}

/// The tour's controls, one bar in one place for every tip: ✕ held to end the tour, the dots
/// over "4 of 12", ‹ Back and › Next (✓ Done on the last tip). While ✕ is touched or hovered its
/// ask rises above it. The bar holds the keyboard while the tour runs: hold Esc to end the tour,
/// ← and → step, Return is Next.
struct TourBar: View {
  let step: TourStep
  let tour: Tour
  /// How far above the bar the ✕ ask reaches while it shows, else 0: the tip keeps clear of it.
  @Binding var ask: CGFloat
  /// How far ✕ (or Esc) has been held, from 0 to 1 (the button library's hold, `HoldCount`).
  @State private var held: CGFloat = 0
  /// ✕ (or Esc) is held: its ask shows.
  @State private var holding = false
  /// The pointer is over ✕: its ask shows.
  @State private var hovering = false
  /// The ✕ ask's height as drawn, to set it above the bar.
  @State private var askHeight: CGFloat = 0
  @FocusState private var focused: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  /// SF Symbols of the bar's buttons.
  static let backSymbol = "chevron.left"
  static let nextSymbol = "chevron.right"
  static let doneSymbol = "checkmark"

  private var asking: Bool { holding || hovering }

  /// The hold that ends the tour, shared by ✕ and Esc.
  private var end: HoldCount {
    HoldCount(seconds: Tokens.Tour.holdSeconds, progress: $held, holding: $holding) { tour.skip() }
  }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Tour.barRadius, style: .continuous)
    HStack(spacing: Tokens.Space.s) {
      TourEndButton(step: step, held: held, reduceMotion: reduceMotion) {
        tour.skip()
      }
      .holdPress(end, slop: Tokens.Tour.holdSlop)
      .onHover { hovering = $0 }
      .overlay(alignment: .topLeading) { endAsk }
      .zIndex(1)
      VStack(spacing: Tokens.Space.xxs) {
        TourDots(step: step, held: held, reduceMotion: reduceMotion)
        Text(TourWords.count(step.number, TourStep.count))
          .font(Tokens.Tour.countFont)
          .monospacedDigit()
          .foregroundStyle(Palette.textTertiary)
      }
      .frame(maxWidth: .infinity)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(TourWords.step(step.number, TourStep.count)))
      Button { tour.back() } label: {
        TourRoundGlyph(symbol: Self.backSymbol, filled: false)
      }
      .buttonStyle(.plain)
      .disabled(step.previous == nil)
      .opacity(step.previous == nil ? Tokens.Tour.buttonOff : 1)
      .accessibilityLabel(Text(TourWords.back))
      Button { tour.next() } label: {
        TourRoundGlyph(symbol: step.next == nil ? Self.doneSymbol : Self.nextSymbol, filled: true)
      }
      .buttonStyle(.plain)
      .keyboardShortcut(.defaultAction)
      .accessibilityLabel(Text(step.next == nil ? TourWords.done : TourWords.next))
    }
    .padding(Tokens.Tour.barPadding)
    .frame(height: Tokens.Tour.barHeight)
    .background { if reduceTransparency { shape.fill(Palette.surface) } }
    .glassEffect(reduceTransparency ? .identity : .regular, in: shape)
    .overlay { shape.strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin) }
    .shadow(color: Palette.scrim.opacity(Tokens.Tour.shadowOpacity), radius: Tokens.Tour.shadowRadius,
      y: Tokens.Tour.shadowDrop)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(TourWords.controls))
    .onChange(of: asking ? askHeight + Tokens.Tour.gap : 0, initial: true) { _, reach in ask = reach }
    .focusable()
    .focusEffectDisabled()
    .focused($focused)
    .onAppear { focused = true }
    .onKeyPress(.rightArrow) {
      tour.next()
      return .handled
    }
    .onKeyPress(.leftArrow) {
      tour.back()
      return .handled
    }
    .holdKeys([.escape], end)
  }

  /// The ✕ ask, risen above the bar over ✕: never over the tip, which keeps clear of it (`ask`).
  @ViewBuilder private var endAsk: some View {
    if asking {
      TourEndAsk(left: step.left)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { askHeight = $0 }
        .offset(y: -(askHeight + Tokens.Tour.gap + Tokens.Tour.barPadding))
        .opacity(askHeight > 0 ? 1 : 0)
        .transition(.opacity)
        .allowsHitTesting(false)
    }
  }
}

/// "Demo data" in a screen's header, left of the environment badge, while the tour shows the demo
/// day (board TourDemo): nothing while the tour does not run. It moves with the header; the
/// tour's layer draws it again where it stands, over its dim (`Tour.demoMark`).
public struct TourDemoMark: View {
  @State private var tour = Container.shared.tour()
  /// Room after the pill, before what follows it in the header.
  let gap: CGFloat

  public init(gap: CGFloat = 0) {
    self.gap = gap
  }

  public var body: some View {
    if tour.running {
      TourDemoPill()
        .tourTarget(.demoMark)
        .padding(.trailing, gap)
    }
  }
}

/// The amber "Demo data" pill: as tall as the environment badge, never lit, never a tip's target.
struct TourDemoPill: View {
  var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      Circle()
        .fill(Palette.warning)
        .frame(width: Tokens.Tour.pillDot, height: Tokens.Tour.pillDot)
      Text(TourWords.demo)
        .font(Tokens.Tour.pillFont)
        .foregroundStyle(Palette.warningText)
        .fixedSize()
    }
    .padding(.horizontal, Tokens.Space.s)
    .padding(.vertical, Tokens.Space.xs)
    .fixedSize()
    .background(Palette.warning.opacity(Tokens.Tour.pillFill), in: Capsule())
    .overlay { Capsule().strokeBorder(Palette.warning, lineWidth: Tokens.Stroke.thin) }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(TourWords.demoSpoken))
  }
}

/// ✕ of the bar: a round button with the ring that fills while it is held. VoiceOver ends the
/// tour at once, with no hold.
struct TourEndButton: View {
  let step: TourStep
  let held: CGFloat
  let reduceMotion: Bool
  let end: () -> Void

  /// SF Symbol of the button.
  static let symbol = "xmark"

  var body: some View {
    TourRoundGlyph(symbol: Self.symbol, filled: false)
      .scaleEffect(held > 0 && !reduceMotion ? Tokens.Tour.heldScale : 1)
      .animation(Tokens.Motion.quick, value: held > 0)
      .overlay {
        ZStack {
          Circle()
            .stroke(Palette.separator.opacity(Tokens.Tour.holdTrack), lineWidth: Tokens.Tour.holdRing)
            .opacity(held > 0 ? 1 : 0)
          Circle()
            .trim(from: 0, to: held)
            .stroke(Palette.loss, style: StrokeStyle(lineWidth: Tokens.Tour.holdRing, lineCap: .round))
            .rotationEffect(Tokens.Tour.holdRingStart)
        }
        .frame(width: Tokens.Tour.holdRingSize, height: Tokens.Tour.holdRingSize)
        .allowsHitTesting(false)
      }
      .contentShape(Circle())
      .accessibilityElement()
      .accessibilityLabel(Text(TourWords.end))
      .accessibilityHint(Text(TourWords.holdToEnd))
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { end() }
  }
}

/// The ask above ✕ while it is touched or hovered: hold to end, and how many tips that leaves out.
struct TourEndAsk: View {
  let left: Int

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(TourWords.holdToEnd).font(Tokens.Typography.subheadlineStrong)
      if left > 0 {
        Text(TourWords.left(left)).font(Tokens.Typography.caption)
      }
    }
    .foregroundStyle(Palette.surface)
    .fixedSize()
    .padding(.horizontal, Tokens.Space.m)
    .padding(.vertical, Tokens.Space.s)
    .background(Palette.textPrimary, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
    .accessibilityHidden(true)
  }
}

/// A round button's face in the bar: on the label colour's faint fill, or filled with the accent
/// and larger (Next, Done).
struct TourRoundGlyph: View {
  let symbol: String
  let filled: Bool

  var body: some View {
    Image(systemName: symbol)
      .font(filled ? Tokens.Tour.nextGlyph : Tokens.Tour.glyph)
      .foregroundStyle(filled ? Palette.onAccent : Palette.textPrimary)
      .frame(width: filled ? Tokens.Tour.nextButton : Tokens.Tour.button,
        height: filled ? Tokens.Tour.nextButton : Tokens.Tour.button)
      .background {
        Circle().fill(filled ? AnyShapeStyle(Palette.accentFill)
          : AnyShapeStyle(Palette.textLabel.opacity(Tokens.Tour.buttonFill)))
      }
      .contentShape(Circle())
  }
}

/// Where the tip is in the tour: a dot per tip, the current one a wide capsule, the ones shown
/// dim accent. While ✕ is held the dots not yet shown fade and shrink with the ring.
struct TourDots: View {
  let step: TourStep
  let held: CGFloat
  let reduceMotion: Bool

  var body: some View {
    HStack(spacing: Tokens.Tour.dotGap) {
      ForEach(TourStep.allCases, id: \.self) { tip in
        Capsule()
          .fill(colour(tip))
          .frame(width: tip == step ? Tokens.Tour.dotCurrent : Tokens.Tour.dot, height: Tokens.Tour.dot)
          .opacity(tip > step ? 1 - (1 - Tokens.Tour.dotGone) * held : 1)
          .scaleEffect(tip > step && !reduceMotion ? 1 - (1 - Tokens.Tour.dotGoneScale) * held : 1)
      }
    }
  }

  private func colour(_ tip: TourStep) -> Color {
    if tip == step { return Palette.accent }
    if tip < step { return Palette.accent.opacity(Tokens.Tour.dotDone) }
    return Palette.separatorStrong
  }
}
