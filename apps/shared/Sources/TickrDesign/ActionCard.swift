import SwiftUI
import TickrKit

// MARK: - the action card

/// A bot command as the button library's action card (mockup page "common", board ButtonLib): a
/// card tinted in its tone with a filled tile holding the command's symbol, the title, a line on
/// what it does, and a TAP or HOLD tag at the trailing end. Tones carry one meaning each: `loss`
/// (red) cannot be undone, `accent` (teal) starts or resumes, `warning` (amber) pauses,
/// `highlight` (violet) turns live trading on.
///
/// A `.tap` card acts on a click or tap. A `.hold` card acts only once held for its seconds: a
/// wash fills the card from the leading edge with a bar along the bottom, a light haptic marks the
/// start and a success haptic the end (iPhone, iPad), and letting go early empties it in
/// `Tokens.Hold.rollbackSeconds` with nothing sent. Space or Return held does the same from the
/// keyboard. VoiceOver and Switch Control get no hold: activating the card asks first, with the
/// same consequence line, and acts on the answer. With Reduce Motion the card fills without
/// shrinking.
///
/// The card never sends twice: once it acted, the screen shows it `loading` ("Sent once · waiting
/// for the broker", a spinner on the tile) until the bot answers, then `done` (a checkmark and
/// the result title). Neither state answers a press.
public struct ActionCard: View {
  /// How the card is pressed: a tap, or a press held for a number of seconds
  /// (`Tokens.Hold`).
  public enum Press: Hashable, Sendable {
    case tap
    case hold(seconds: Double)
  }

  /// Where the command stands: ready to press, sent and waiting for the bot, or done.
  public enum Phase: Hashable, Sendable {
    case ready, loading, done
  }

  let content: ActionCardContent
  let press: Press
  let phase: Phase
  let action: () -> Void

  /// - Parameters:
  ///   - title: the command, as "Stop the bot".
  ///   - done: the title once the bot carried it out, as "Bot stopped".
  ///   - consequence: one line on what it does, as "Positions stay at the broker with their stops".
  ///   - symbol: the SF Symbol on the tile.
  ///   - tone: the card's colour, by meaning (see the type's description).
  ///   - tag: a `CommandTag` pill after the title, as "DEMO" while commands go to the demo day.
  public init(
    _ title: Text, done: Text, consequence: Text, symbol: String, tone: Tone, press: Press = .tap,
    phase: Phase = .ready, tag: Text? = nil, action: @escaping () -> Void
  ) {
    content = ActionCardContent(title: title, done: done, consequence: consequence, symbol: symbol, tone: tone,
      held: press != .tap, tag: tag)
    self.press = press
    self.phase = phase
    self.action = action
  }

  public var body: some View {
    Group {
      switch press {
      case .tap:
        Button { Self.act(phase, action) } label: { content.title }
          .buttonStyle(ActionCardTap(content: content, phase: phase))
      case .hold(let seconds):
        ActionCardHold(content: content, phase: phase, seconds: seconds, action: action)
      }
    }
    // Sent or done, the card answers nothing until the screen makes it ready again.
    .allowsHitTesting(phase == .ready)
  }

  /// Runs `action` only while the card is ready. Hit testing stops a finger or the pointer, not
  /// VoiceOver, Switch Control or the keyboard, so every way of acting goes through here.
  static func act(_ phase: Phase, _ action: () -> Void) {
    guard phase == .ready else { return }
    action()
  }

  /// A hold that ends: acts only on the commands' destination it began on (`commandsOnDemo`).
  /// A hold that spans a switch between the demo day and the bot (the tour ending by itself)
  /// never sends to the other one, and a card whose scene never said where its commands go
  /// (nil) never acts.
  static func actAfterHold(_ phase: Phase, began: Bool?, now: Bool?, _ action: () -> Void) {
    guard let now, began == now else { return }
    act(phase, action)
  }
}

extension EnvironmentValues {
  /// Where the screen's commands go now: true while they go to the demo day (its switch on, or
  /// the tour running), false while they go to the bot. Set at the root of every scene that
  /// shows hold cards; a hold card lets go when it changes. Unset (nil), a hold card never acts:
  /// there is no default destination.
  @Entry public var commandsOnDemo: Bool?
}

/// What an action card shows.
struct ActionCardContent {
  let title: Text
  let done: Text
  let consequence: Text
  let symbol: String
  let tone: Tone
  let held: Bool
  let tag: Text?
}

/// A tap card: the face, pressed while the finger or the pointer is down.
private struct ActionCardTap: ButtonStyle {
  let content: ActionCardContent
  let phase: ActionCard.Phase

  func makeBody(configuration: Configuration) -> some View {
    ActionCardFace(content: content, phase: phase, pressed: configuration.isPressed, progress: 0)
  }
}

/// A hold card. The action runs once the press has lasted `seconds`; released early, or moved
/// further than `Tokens.Hold.slop`, it is cancelled and nothing runs.
private struct ActionCardHold: View {
  @Environment(\.isEnabled) private var enabled
  @State private var holding = false
  @State private var progress: CGFloat = 0
  @State private var confirming = false
  /// Where the commands went as the hold began (`commandsOnDemo`); nil before the first press.
  @State private var holdOnDemo: Bool?
  @Environment(\.commandsOnDemo) private var onDemo
  /// Haptic triggers: a hold began, a hold completed.
  @State private var began = 0
  @State private var completed = 0
  let content: ActionCardContent
  let phase: ActionCard.Phase
  let seconds: Double
  let action: () -> Void

  var body: some View {
    ActionCardFace(content: content, phase: phase, pressed: holding, progress: progress)
      .holdPress(count)
      .focusable(enabled && phase == .ready)
      .holdKeys([.space, .return], count)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(content.title)
      .accessibilityValue(content.consequence)
      .accessibilityHint(Text(ButtonText.confirmHint))
      .accessibilityAddTraits(.isButton)
      // VoiceOver and Switch Control skip the hold: the card asks once, then acts.
      .accessibilityAction {
        guard enabled, phase == .ready else { return }
        confirming = true
      }
      .confirmationDialog(content.title, isPresented: $confirming, titleVisibility: .visible) {
        Button(role: content.tone == .loss ? .destructive : nil) { ActionCard.act(phase, action) } label: {
          content.title
        }
        Button(role: .cancel) {} label: { Text(ButtonText.cancel) }
      } message: {
        content.consequence
      }
      .sensoryFeedback(.impact(weight: .light), trigger: began)
      .sensoryFeedback(.success, trigger: completed)
      // The commands now go elsewhere (the demo day or the bot): a hold in progress lets go.
      .onChange(of: onDemo) { count.release() }
  }

  /// The shared hold: the wash runs while held, and the action runs once at its end (the card
  /// then waits for the screen's new phase).
  private var count: HoldCount {
    HoldCount(seconds: seconds, enabled: enabled && phase == .ready, progress: $progress, holding: $holding,
      began: {
        began += 1
        holdOnDemo = onDemo
      }, action: {
        completed += 1
        ActionCard.actAfterHold(phase, began: holdOnDemo, now: onDemo, action)
      })
  }
}

/// How an action card looks in each state.
private struct ActionCardFace: View {
  @Environment(\.isEnabled) private var enabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ScaledMetric(relativeTo: .body) private var tileSide = Tokens.ActionCard.tile
  @State private var hovered = false
  let content: ActionCardContent
  let phase: ActionCard.Phase
  let pressed: Bool
  let progress: CGFloat

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.ActionCard.radius, style: .continuous)
    let tone = content.tone
    HStack(spacing: Tokens.ActionCard.gap) {
      tile
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        HStack(spacing: Tokens.Space.xs) {
          (phase == .done ? content.done : content.title)
            .font(Tokens.ActionCard.title)
            .foregroundStyle(Palette.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.opacity)
          if let tag = content.tag { CommandTag(tag) }
        }
        (phase == .loading ? Text(ButtonText.sentOnce) : content.consequence)
          .font(Tokens.ActionCard.consequence)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
          .contentTransition(.opacity)
      }
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      Text(content.held ? ButtonText.hold : ButtonText.tap)
        .font(Tokens.Typography.badge)
        .foregroundStyle(content.held ? tone.text : Palette.textTertiary)
        .fixedSize()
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

  /// Under the pointer an enabled, ready card lights its border.
  private var lit: Bool { enabled && hovered && phase == .ready }

  /// The hold's wash over the card and its bar along the bottom edge, as wide as the hold has run.
  private var holdFill: some View {
    GeometryReader { geometry in
      let width = geometry.size.width * progress
      ZStack(alignment: .bottomLeading) {
        Rectangle().fill(content.tone.fill.opacity(Tokens.ActionCard.wash))
          .frame(width: width)
        Rectangle().fill(content.tone.fill)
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

#Preview {
  // Every tone, press and phase; the library's own words stand in for a command's.
  let title = Text(ButtonText.tap)
  let line = Text(ButtonText.sentOnce)
  VStack(spacing: Tokens.Space.s) {
    ActionCard(title, done: title, consequence: line, symbol: "pause.fill", tone: .warning) {}
    ActionCard(title, done: title, consequence: line, symbol: "play.fill", tone: .accent,
      press: .hold(seconds: Tokens.Hold.startSeconds)) {}
    ActionCard(title, done: title, consequence: line, symbol: "power", tone: .loss,
      press: .hold(seconds: Tokens.Hold.stopSeconds), phase: .loading) {}
    ActionCard(title, done: title, consequence: line, symbol: "bolt.fill", tone: .highlight,
      press: .hold(seconds: Tokens.Hold.liveOnSeconds), phase: .done) {}
  }
  .padding()
}
