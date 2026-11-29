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
  /// How far ✕ (or Esc) has been held, from 0 to 1.
  @State private var held = 0.0
  /// ✕ (or Esc) is pressed: its ask shows.
  @State private var pressing = false
  /// The pointer is over ✕: its ask shows.
  @State private var hovering = false
  /// The hold reached its end and the tour ends: the ring stays full.
  @State private var ending = false
  /// The ✕ ask's height as drawn, to set it above the bar.
  @State private var askHeight: CGFloat = 0
  /// Esc is down: its hold runs.
  @State private var escape: Task<Void, Never>?
  @FocusState private var focused: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

  /// SF Symbols of the bar's buttons.
  static let backSymbol = "chevron.left"
  static let nextSymbol = "chevron.right"
  static let doneSymbol = "checkmark"

  private var asking: Bool { pressing || hovering }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Tour.barRadius, style: .continuous)
    HStack(spacing: Tokens.Space.s) {
      TourEndButton(step: step, held: held, reduceMotion: reduceMotion) {
        tour.skip()
      }
      .onLongPressGesture(minimumDuration: Tokens.Tour.holdSeconds, maximumDistance: Tokens.Tour.holdSlop) {
        end()
      } onPressingChanged: { pressed in
        pressing = pressed
        if pressed { startHold() } else { resetHold() }
      }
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
    // The tour shows the demo day: said on the bar's top edge, in one place on every screen.
    .overlay(alignment: .top) {
      TourDemoPill().offset(y: -Tokens.Tour.pillHeight / 2)
    }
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
    .onKeyPress(.escape, phases: .all) { press in
      if press.phase == .repeat { return .handled }
      if press.phase == .down {
        holdEscape()
      } else {
        escape?.cancel()
        escape = nil
        pressing = false
        resetHold()
      }
      return .handled
    }
    .onDisappear { escape?.cancel() }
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

  private func startHold() {
    withAnimation(.linear(duration: Tokens.Tour.holdSeconds)) { held = 1 }
  }

  /// Let go before the end: the ring empties. (`held` is already 1 while its animation runs, so
  /// only `ending` tells a finished hold from one let go.)
  private func resetHold() {
    guard !ending else { return }
    withAnimation(reduceMotion ? nil : .easeOut(duration: Tokens.Tour.holdResetSeconds)) { held = 0 }
  }

  /// Esc held down: the ring fills, and the tour ends when it is full unless Esc came up first.
  private func holdEscape() {
    guard escape == nil else { return }
    pressing = true
    startHold()
    escape = Task {
      try? await Task.sleep(for: .seconds(Tokens.Tour.holdSeconds))
      guard !Task.isCancelled else { return }
      end()
    }
  }

  private func end() {
    ending = true
    held = 1
    pressing = false
    tour.skip()
  }
}

/// The pill on the tour bar's top edge while the tour shows the demo day: never lit, never a
/// target.
struct TourDemoPill: View {
  var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      Circle()
        .fill(Palette.warning)
        .frame(width: Tokens.Tour.pillDot, height: Tokens.Tour.pillDot)
      Text(TourWords.demo)
        .font(Tokens.Typography.subheadlineStrong)
        .foregroundStyle(Palette.warningText)
        .fixedSize()
    }
    .padding(.horizontal, Tokens.Space.m)
    .frame(height: Tokens.Tour.pillHeight)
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
  let held: Double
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
  let held: Double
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
