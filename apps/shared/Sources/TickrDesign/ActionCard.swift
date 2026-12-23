import SwiftUI
import TickrKit

// MARK: - the action card

/// A bot command as the button library's action (mockup board ButtonLib): a glass button with its
/// symbol on a tile in its tone, and under it a line on what it does. The button's second line says
/// how it stands: "Hold" where a hold is needed ("Keep holding" while it runs), what it waits for,
/// why the last press was not carried out, or why it is off (`commandOff`). Tones carry one meaning
/// each: `loss` (red) cannot be undone, `accent` (teal) starts or resumes, `warning` (amber) pauses,
/// `highlight` (violet) turns live trading on.
///
/// A `.tap` card acts on a click or tap. A `.hold` card acts only once held for its seconds: a
/// fill runs across the button from the leading edge, a light haptic marks the
/// start and a success haptic the end (iPhone, iPad), and letting go early empties it in
/// `Tokens.Hold.rollbackSeconds` with nothing sent. Space or Return held does the same from the
/// keyboard. VoiceOver and Switch Control get no hold: activating the card asks first, with the
/// same consequence line, and acts on the answer. With Reduce Motion the button fills without
/// shrinking.
///
/// The card never sends twice: once it acted, the screen shows it `loading` (a spinner for the symbol,
/// what is under way and what it waits for: "Stopping the bot", "Waiting for the bot") until the
/// bot answers, then `done` (a checkmark and the result title). Neither state answers a press. It is
/// as tall as its tallest state from the start, so nothing below it moves under the finger.
public struct ActionCard: View {
  /// How the card is pressed: a tap, or a press held for a number of seconds
  /// (`Tokens.Hold`).
  public enum Press: Hashable, Sendable {
    case tap
    case hold(seconds: Double)
  }

  /// Where the command stands: ready to press, sent and waiting for the bot, or done.
  public enum Phase: CaseIterable, Hashable, Sendable {
    case ready, loading, done
  }

  let content: ActionCardContent
  let press: Press
  let phase: Phase
  let action: () -> Void
  /// The line is written once under the whole group (`SharedLineCards`).
  @Environment(\.commandLineShared) private var lineShared
  @Environment(\.isEnabled) private var enabled
  @Environment(\.commandNote) private var note
  @Environment(\.commandRest) private var rest

  /// - Parameters:
  ///   - title: the command, as "Stop the bot".
  ///   - done: the title once the bot carried it out, as "Bot stopped".
  ///   - consequence: one line under the button on what it does, as "Positions stay at the broker with their stops".
  ///   - symbol: the SF Symbol on the tile.
  ///   - tone: the tile's colour, by meaning (see the type's description).
  ///   - doneLine: the line under `done`; nil keeps `consequence`.
  ///   - busy: the title while loading, as "Stopping the bot"; nil keeps `title`.
  ///   - busyLine: the button's second line while loading; nil says it waits for the bot.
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
    VStack(spacing: Tokens.Buttons.lineGap) {
      Group {
        switch press {
        case .tap:
          Button { Self.act(phase, action) } label: { content.title(in: phase) }
            .accessibilityLabel(content.title(in: phase))
            .accessibilityValue(spoken)
            .buttonStyle(ActionCardTap(content: content, phase: phase))
        case .hold(let seconds):
          ActionCardHold(content: content, phase: phase, seconds: seconds, spoken: spoken, action: action)
        }
      }
      // Sent or done, the card answers nothing until the screen makes it ready again.
      .allowsHitTesting(phase == .ready)
      if !lineShared {
        ZStack(alignment: .top) {
          content.consequence.commandLine().hidden()
          content.doneLine.commandLine().hidden()
          (phase == .done ? content.doneLine : content.consequence).commandLine()
        }
        // The button's value already says it.
        .accessibilityHidden(true)
      }
    }
    .animation(Tokens.Motion.quick, value: phase)
  }

  /// What VoiceOver reads after the title: how the command stands, else what it does.
  private var spoken: Text {
    switch phase {
    case .loading: content.busyLine
    case .done: content.doneLine
    case .ready:
      if let note { Text(verbatim: note) } else if !enabled, let rest { Text(rest.text) } else { content.consequence }
    }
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
  /// The refused hold's amber fill is draining.
  @State private var refused = false
  @State private var refusalNotice = Container.shared.holdRefusals()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let content: ActionCardContent
  let phase: ActionCard.Phase
  let seconds: Double
  let spoken: Text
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
      .accessibilityValue(spoken)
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

  /// The shared hold: the fill runs while held, and the action runs once at its end (the card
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

  /// Held to the end and nothing sent: the fill turns amber and drains back as the card shakes,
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

/// How an action card's button looks in each state.
private struct ActionCardFace: View {
  @Environment(\.isEnabled) private var enabled
  @Environment(\.commandNote) private var note
  @Environment(\.commandNoteKept) private var kept
  @Environment(\.commandRest) private var rest
  @Environment(\.commandAsking) private var asking
  let content: ActionCardContent
  let phase: ActionCard.Phase
  let pressed: Bool
  let progress: CGFloat
  /// A refused hold drains in warning amber.
  var refused = false

  var body: some View {
    // As tall as its tallest state from the start: a card that grew or shrank once pressed would
    // bring the card below it, ready to be held, under the finger.
    ZStack(alignment: .leading) {
      ForEach(ActionCard.Phase.allCases, id: \.self) { other in
        words(other, line: content.line(in: other, holding: false)).hidden()
      }
      if let kept { words(.ready, line: .refused(Text(verbatim: kept))).hidden() }
      words(phase, line: line)
    }
    .font(Tokens.Buttons.title)
    .modifier(ButtonFace(look: .glass(content.tone), pressed: pressed, enabled: enabled, answers: phase == .ready,
      fills: true, progress: progress, refused: refused))
  }

  private func words(_ phase: ActionCard.Phase, line: ButtonLine?) -> some View {
    ButtonWords(look: .glass(content.tone), tone: tone, enabled: enabled, waiting: phase == .loading && !asking,
      held: progress > 0, line: line) {
      Image(systemName: symbol)
    } title: {
      content.title(in: phase).contentTransition(.opacity)
    }
  }

  /// Why the last press was not carried out, until the next one.
  private var refusal: String? { phase == .ready && !pressed ? note : nil }

  private var line: ButtonLine? {
    if let refusal { return .refused(Text(verbatim: refusal)) }
    if phase == .ready, !enabled, let rest { return .plain(Text(rest.text)) }
    return content.line(in: phase, holding: pressed)
  }

  private var tone: Tone { phase == .done ? .profit : refusal != nil ? .warning : content.tone }

  /// The command's symbol; a lock while the device asks the owner; a checkmark when done; an
  /// exclamation mark after a refusal.
  private var symbol: String {
    switch phase {
    case .loading: Symbols.ownerAsked
    case .done: Symbols.done
    case .ready: refusal != nil ? Symbols.refused : content.symbol
    }
  }
}

// MARK: - what a command's place tells its button

extension EnvironmentValues {
  /// Set by `SharedLineCards`: the cards inside leave their line to the group's one line.
  @Entry var commandLineShared = false
  /// Set by `FollowedCard`: why the last press was not carried out, and the words of the one before,
  /// whose room the button keeps until the new press ended (`CommandDesk.keptNote`).
  @Entry var commandNote: String?
  @Entry var commandNoteKept: String?
  /// Set by `FollowedCard` while the device asks the owner: nothing is sent yet.
  @Entry var commandAsking = false
  /// Why the command is off (`commandOff`).
  @Entry var commandRest: CommandRest?
}

public extension View {
  /// The screen writes the command's line itself, beside the button instead of under it.
  func commandLineBeside() -> some View { environment(\.commandLineShared, true) }

  /// Switches the command off while `off`, its button saying why (nil: the screen says it already).
  func commandOff(_ off: Bool, _ reason: CommandRest?) -> some View {
    disabled(off).environment(\.commandRest, off ? reason : nil)
  }
}

extension Text {
  /// The line under a command button: what it does.
  func commandLine() -> some View {
    font(Tokens.Buttons.line)
      .foregroundStyle(Palette.textSecondary)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .contentTransition(.opacity)
      .frame(idealWidth: Tokens.Buttons.lineIdeal, maxWidth: .infinity)
  }
}

/// Commands that share one line under them, for a pair with the same consequence (Pause entries and
/// Stop the bot both leave the positions' stops at the broker). What each waits for, and why its last
/// press was not carried out, stand in its own button.
public struct SharedLineCards<Cards: View>: View {
  let line: LocalizedStringResource
  let cards: Cards

  public init(_ line: LocalizedStringResource, @ViewBuilder cards: () -> Cards) {
    self.line = line
    self.cards = cards()
  }

  public var body: some View {
    VStack(spacing: Tokens.Buttons.lineGap) {
      cards.environment(\.commandLineShared, true)
      Text(line).commandLine()
    }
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
