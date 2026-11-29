import SwiftUI
import TickrKit

// A tour tip and its row of round buttons (TourHost.swift; mockup board PTipCtl): ✕ held to end
// the tour, the progress dots, ‹ Back and › Next.

/// One tip, in the system's tip style: its title and sentence, then its row of round buttons:
/// ✕ held to end the tour, the progress dots, ‹ Back and › Next (✓ Done on the last tip).
struct TourTip: View {
  let step: TourStep
  let tour: Tour
  /// The Mac's screens (on the Mac or an iPad): their own words where the iPhone's differ.
  let regular: Bool
  /// The tip stands below its target: the ✕ ask goes under the tip, away from the target and
  /// never over the tip itself; above it otherwise.
  var below = true
  /// How far ✕ (or Esc) has been held, from 0 to 1.
  @State private var held = 0.0
  /// ✕ (or Esc) is pressed: its ask shows over ✕.
  @State private var pressing = false
  /// The pointer is over ✕: its ask shows over it.
  @State private var hovering = false
  /// The ✕ ask's height as drawn, to set it off the tip's edge.
  @State private var askHeight: CGFloat = 0
  /// Esc is down: its hold runs.
  @State private var escape: Task<Void, Never>?
  @FocusState private var focused: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Text(step.title(regular: regular))
        .font(Tokens.Typography.headline)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
      if let message = step.message(regular: regular) {
        Text(message)
          .font(Tokens.Typography.subheadline)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
      }
      HStack(spacing: Tokens.Space.s) {
        TourEndButton(step: step, held: held, asking: pressing || hovering, reduceMotion: reduceMotion) {
          tour.skip()
        }
        .onLongPressGesture(minimumDuration: Tokens.Tour.holdSeconds, maximumDistance: Tokens.Tour.holdSlop) {
          end()
        } onPressingChanged: { pressed in
          pressing = pressed
          if pressed { startHold() } else { resetHold() }
        }
        .onHover { hovering = $0 }
        .zIndex(1)
        TourDots(step: step, held: held, reduceMotion: reduceMotion)
          .frame(maxWidth: .infinity)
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
      .padding(.top, Tokens.Space.xs)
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
    .overlay(alignment: below ? .bottomLeading : .topLeading) { endAsk }
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
    .accessibilityAction(.escape) { tour.skip() }
    // The keyboard: hold Esc to end the tour, → and ← step, Return is Next. The tip takes the
    // keyboard while it shows.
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

  /// The ✕ ask, outside the tip on the side away from the target, a gap off its edge: it never
  /// covers the tip's words or buttons.
  @ViewBuilder private var endAsk: some View {
    if pressing || hovering {
      let shift = askHeight + Tokens.Tour.gap
      TourEndAsk(left: step.left)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { askHeight = $0 }
        .offset(y: below ? shift : -shift)
        .opacity(askHeight > 0 ? 1 : 0)
        .transition(.opacity)
        .allowsHitTesting(false)
    }
  }

  /// SF Symbols of the row's buttons.
  static let backSymbol = "chevron.left"
  static let nextSymbol = "chevron.right"
  static let doneSymbol = "checkmark"

  private func startHold() {
    withAnimation(.linear(duration: Tokens.Tour.holdSeconds)) { held = 1 }
  }

  private func resetHold() {
    guard held < 1 else { return }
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
    held = 1
    pressing = false
    tour.skip()
  }
}

/// ✕ of the tip: a round button with the ring that fills while it is held, and its ask over it.
/// VoiceOver ends the tour at once, with no hold.
struct TourEndButton: View {
  let step: TourStep
  let held: Double
  let asking: Bool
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

/// The ask over ✕ while it is touched or hovered: hold to end, and how many tips that leaves out.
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

/// A round button's face in the tip's row: on the label colour's faint fill, or filled with the
/// accent (Next, Done).
struct TourRoundGlyph: View {
  let symbol: String
  let filled: Bool

  var body: some View {
    Image(systemName: symbol)
      .font(Tokens.Tour.glyph)
      .foregroundStyle(filled ? Palette.onAccent : Palette.textPrimary)
      .frame(width: Tokens.Tour.button, height: Tokens.Tour.button)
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
    .accessibilityElement()
    .accessibilityLabel(Text(TourWords.step(step.number, TourStep.count)))
  }

  private func colour(_ tip: TourStep) -> Color {
    if tip == step { return Palette.accent }
    if tip < step { return Palette.accent.opacity(Tokens.Tour.dotDone) }
    return Palette.separatorStrong
  }
}
