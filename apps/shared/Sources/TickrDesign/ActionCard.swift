import SwiftUI
import TickrKit

// MARK: - the action card

/// A bot command as the button library's action card (mockup page "common", board ButtonLib): a
/// card tinted in its tone with a filled tile holding the command's symbol, the title, a line on
/// what it does, and a HOLD tag at the trailing end where a hold is needed. Tones carry one meaning each: `loss`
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
/// The card never sends twice: once it acted, the screen shows it `loading` (a spinner on the tile,
/// what is under way and what it waits for: "Stopping the bot", "Waiting for the bot") until the
/// bot answers, then `done` (a checkmark and the result title). Neither state answers a press.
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
  ///   - doneLine: the line under `done`; nil keeps `consequence`.
  ///   - busy: the title while loading, as "Stopping the bot"; nil keeps `title`.
  ///   - busyLine: the line while loading; nil says it waits for the bot.
  public init(
    _ title: Text, done: Text, consequence: Text, symbol: String, tone: Tone, press: Press = .tap,
    phase: Phase = .ready, doneLine: Text? = nil, busy: Text? = nil, busyLine: Text? = nil,
    action: @escaping () -> Void
  ) {
    content = ActionCardContent(title: title, done: done, consequence: consequence, symbol: symbol, tone: tone,
      held: press != .tap, doneLine: doneLine ?? consequence, busy: busy ?? title,
      busyLine: busyLine ?? Text(ButtonText.waiting))
    self.press = press
    self.phase = phase
    self.action = action
  }

  public var body: some View {
    Group {
      switch press {
      case .tap:
        Button { Self.act(phase, action) } label: { content.title(in: phase) }
          .accessibilityLabel(content.title(in: phase))
          .accessibilityValue(content.line(in: phase))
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

  /// The launch argument that makes a completed hold refuse as if its destination switched,
  /// sending nothing, for screenshots of the refusal (board HoldRefuse): debug builds on a
  /// Simulator only.
  static let fakeRefusalArgument = "-tickr-fake-hold-refusal"

  /// Whether a completed hold fakes its refusal: only when the launch asked for it and only while
  /// the commands go to the demo day, so a command to the bot (Stop, Close all) is never held up.
  static func fakesRefusal(_ asked: Bool, onDemo: Bool?) -> Bool {
    asked && onDemo == true
  }

  /// A hold that ends: acts only on the commands' destination it began on (`commandsOnDemo`).
  /// A hold that spans a switch between the demo day and the bot (the tour ending by itself)
  /// never sends to the other one, and a card whose scene never said where its commands go
  /// (nil) never acts. Returns why it did not act, nil when it did (or the card was not ready).
  @discardableResult
  static func actAfterHold(_ phase: Phase, began: Bool?, now: Bool?, _ action: () -> Void) -> HoldRefusal.Cause? {
    guard let now else { return .unwired }
    guard began == now else { return .switched }
    act(phase, action)
    return nil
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
  let doneLine: Text
  let busy: Text
  let busyLine: Text

  func title(in phase: ActionCard.Phase) -> Text {
    switch phase {
    case .ready: title
    case .loading: busy
    case .done: done
    }
  }

  func line(in phase: ActionCard.Phase) -> Text {
    switch phase {
    case .ready: consequence
    case .loading: busyLine
    case .done: doneLine
    }
  }

  /// HOLD tells how to press, so it shows only while the card can be pressed.
  func showsHold(in phase: ActionCard.Phase) -> Bool { held && phase == .ready }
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
  /// Haptic triggers: a hold began, a hold completed, a hold held to its end refused.
  @State private var began = 0
  @State private var completed = 0
  @State private var refusals = 0
  /// The refused hold's amber wash is draining.
  @State private var refused = false
  @State private var refusalNotice = Container.shared.holdRefusals()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let content: ActionCardContent
  let phase: ActionCard.Phase
  let seconds: Double
  let action: () -> Void

  var body: some View {
    // The animator's closure is Sendable: it takes the setting's value, not the view's property.
    let still = reduceMotion
    return ActionCardFace(content: content, phase: phase, pressed: holding, progress: progress, refused: refused)
      // A refused hold shakes the card, once (none with Reduce Motion).
      .keyframeAnimator(initialValue: CGFloat.zero, trigger: refusals) { view, x in
        view.offset(x: still ? 0 : x)
      } keyframes: { _ in
        let step = Tokens.Hold.refuseSeconds / Double(Tokens.Hold.refuseShake.count)
        let shake = Tokens.Hold.refuseShake
        KeyframeTrack {
          LinearKeyframe(shake[0], duration: step)
          LinearKeyframe(shake[1], duration: step)
          LinearKeyframe(shake[2], duration: step)
          LinearKeyframe(shake[3], duration: step)
          LinearKeyframe(shake[4], duration: step)
        }
      }
      .holdPress(count)
      .focusable(enabled && phase == .ready)
      .holdKeys([.space, .return], count)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(content.title(in: phase))
      .accessibilityValue(content.line(in: phase))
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
      #if os(iOS)
      .sensoryFeedback(.warning, trigger: refusals)
      #endif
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
        if let cause = ActionCard.fakesRefusal(Self.fakeRefusalAsked, onDemo: onDemo) ? .switched
          : ActionCard.actAfterHold(phase, began: holdOnDemo, now: onDemo, action) {
          refuse(cause)
        } else {
          completed += 1
        }
      })
  }

  /// Whether the launch asked for faked refusals (`ActionCard.fakeRefusalArgument`): debug builds
  /// on a Simulator only; never asked on a device or in a release build.
  #if DEBUG && targetEnvironment(simulator)
  private static let fakeRefusalAsked = ProcessInfo.processInfo.arguments.contains(ActionCard.fakeRefusalArgument)
  #else
  private static let fakeRefusalAsked = false
  #endif

  /// Held to the end and nothing sent: the wash turns amber and drains back as the card shakes,
  /// the window's notice says why, and the card is ready to hold again.
  private func refuse(_ cause: HoldRefusal.Cause) {
    refusals += 1
    refused = true
    refusalNotice.report(cause)
    var still = Transaction()
    still.disablesAnimations = true
    withTransaction(still) { progress = 1 }
    withAnimation(.easeOut(duration: Tokens.Hold.refuseSeconds)) {
      progress = 0
    } completion: {
      refused = false
    }
  }
}

/// How an action card looks in each state.
private struct ActionCardFace: View {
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
    // At accessibility text sizes the tile and the tag take a row of their own above the words,
    // so the title and the line get the card's whole width and break only between words.
    Group {
      if typeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: Tokens.ActionCard.gap) {
          HStack(spacing: Tokens.ActionCard.gap) {
            tile
            Spacer(minLength: Tokens.ActionCard.gap)
            tag
          }
          words
        }
      } else {
        HStack(spacing: Tokens.ActionCard.gap) {
          tile
          words
          tag
        }
      }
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

  /// The title over the line on what the command does.
  private var words: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      title.fixedSize(horizontal: false, vertical: true)
      content.line(in: phase)
        .font(Tokens.ActionCard.consequence)
        .foregroundStyle(Palette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
        .contentTransition(.opacity)
    }
    .multilineTextAlignment(.leading)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// HOLD at the trailing end of a card that is ready to be held.
  @ViewBuilder private var tag: some View {
    if content.showsHold(in: phase) {
      Text(ButtonText.hold)
        .font(Tokens.Typography.badge)
        // A disabled card's tag is quiet: a bright HOLD would invite a press that does nothing.
        .foregroundStyle(enabled ? content.tone.text : Palette.textTertiary)
        .fixedSize()
    }
  }

  private var title: some View {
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

#Preview {
  // Every tone, press and phase; the library's own words stand in for a command's.
  let title = Text(ButtonText.hold)
  let line = Text(ButtonText.waiting)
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
