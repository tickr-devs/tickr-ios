import SwiftUI
import TickrKit

/// How an action card looks in each state.
struct ActionCardFace: View {
  @Environment(\.isEnabled) private var enabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var typeSize
  @ScaledMetric(relativeTo: .body) private var tileSide = Tokens.ActionCard.tile
  @State private var hovered = false
  let content: ActionCardContent
  let phase: ActionCard.Phase
  let pressed: Bool
  let progress: CGFloat
  /// A refused hold drains: the wash and its bar in warning amber.
  var refused = false

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.ActionCard.radius, style: .continuous)
    let tone = content.tone
    // As tall as its tallest state from the start: a card that shrank once pressed would bring the
    // card below it, ready to be held, under the finger.
    ZStack(alignment: .leading) {
      ForEach(ActionCard.Phase.allCases, id: \.self) { other in
        row(other) { Color.clear.frame(width: tileSide, height: tileSide) }.hidden()
      }
      row(phase) { tile }
    }
    .padding(.leading, Tokens.ActionCard.leading)
    .padding(.trailing, Tokens.ActionCard.trailing)
    .padding(.top, Tokens.ActionCard.top)
    .padding(.bottom, Tokens.ActionCard.bottom)
    .frame(maxWidth: .infinity, minHeight: Tokens.ActionCard.height, alignment: .leading)
    .background {
      shape.fill(Palette.surface)
        .overlay(shape.fill(LinearGradient(
          colors: [tone.fill.opacity(Tokens.ActionCard.tintTop), tone.fill.opacity(Tokens.ActionCard.tintBottom)],
          startPoint: .top, endPoint: .bottom)))
    }
    .overlay { holdFill.clipShape(shape) }
    .overlay {
      shape.strokeBorder(tone.fill.opacity(lit ? Tokens.ActionCard.borderHover : Tokens.ActionCard.border),
        lineWidth: Tokens.Stroke.thin)
    }
    .contentShape(shape)
    .opacity(enabled ? 1 : Tokens.ActionCard.disabledOpacity)
    .scaleEffect(pressed && enabled && !reduceMotion ? Tokens.ActionCard.pressedScale : 1)
    .animation(Tokens.Motion.quick, value: pressed)
    .animation(Tokens.Motion.quick, value: hovered)
    .animation(Tokens.Motion.quick, value: phase)
    .onHover { hovered = $0 }
  }

  /// The card's words in `phase` with the tile and the tag. At accessibility text sizes the two take
  /// a row of their own above the words, so the title and the line get the card's whole width and
  /// break only between words.
  @ViewBuilder private func row(_ phase: ActionCard.Phase, @ViewBuilder tile: () -> some View) -> some View {
    if typeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: Tokens.ActionCard.gap) {
        HStack(spacing: Tokens.ActionCard.gap) {
          tile()
          Spacer(minLength: Tokens.ActionCard.gap)
          tag(phase)
        }
        words(phase)
      }
    } else {
      HStack(spacing: Tokens.ActionCard.gap) {
        tile()
        words(phase)
        tag(phase)
      }
    }
  }

  /// The title over the line on what the command does.
  private func words(_ phase: ActionCard.Phase) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      title(phase).fixedSize(horizontal: false, vertical: true)
      if content.consequenceShown {
        content.line(in: phase)
          .font(Tokens.ActionCard.consequence)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
          .contentTransition(.opacity)
      }
    }
    .multilineTextAlignment(.leading)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// HOLD at the trailing end of a card that is ready to be held.
  @ViewBuilder private func tag(_ phase: ActionCard.Phase) -> some View {
    if content.showsHold(in: phase) {
      Text(ButtonText.hold)
        .font(Tokens.Typography.badge)
        // A disabled card's tag is quiet: a bright HOLD would invite a press that does nothing.
        .foregroundStyle(enabled ? content.tone.text : Palette.textTertiary)
        .fixedSize()
    }
  }

  private func title(_ phase: ActionCard.Phase) -> some View {
    content.title(in: phase)
      .font(Tokens.ActionCard.title)
      .foregroundStyle(Palette.textPrimary)
      .contentTransition(.opacity)
  }

  /// Under the pointer an enabled, ready card lights its border.
  private var lit: Bool { enabled && hovered && phase == .ready }

  /// The hold's wash over the card and its bar along the bottom edge, as wide as the hold has run.
  private var holdFill: some View {
    GeometryReader { geometry in
      let width = geometry.size.width * progress
      let fill = refused ? Palette.warning : content.tone.fill
      ZStack(alignment: .bottomLeading) {
        Rectangle().fill(fill.opacity(Tokens.ActionCard.wash))
          .frame(width: width)
        Rectangle().fill(fill)
          .frame(width: width, height: Tokens.ActionCard.bar)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
    .allowsHitTesting(false)
  }

  /// The tile: the symbol on the tone; a spinner while the command waits; a checkmark when done.
  private var tile: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.ActionCard.tileRadius, style: .continuous)
    return ZStack {
      shape.fill(phase == .loading ? content.tone.fill.opacity(Tokens.ActionCard.tileLoading) : content.tone.fill)
      switch phase {
      case .loading:
        Spinner(color: content.tone.text)
      case .done:
        Image(systemName: Symbols.passed)
          .font(Tokens.ActionCard.tileSymbol)
          .foregroundStyle(Palette.onActionTile)
      case .ready:
        Image(systemName: content.symbol)
          .font(Tokens.ActionCard.tileSymbol)
          .foregroundStyle(Palette.onActionTile)
      }
    }
    .frame(width: tileSide, height: tileSide)
    .accessibilityHidden(true)
  }
}
