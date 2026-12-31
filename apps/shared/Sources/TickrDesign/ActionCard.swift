import SwiftUI
import TickrKit

// MARK: - the action card

/// A bot command as the button library's action (mockup board ButtonLib): a glass button with its
/// symbol on a tile in its tone, and under it a line on what it does, or for `Tokens.Hold.missedSeconds`
/// why the press just before did not count (`MissedPress`). The button's second line says how it
/// stands: "Hold" where a hold is needed ("Keep holding" while it runs), what it waits for, why the
/// last press was not carried out, or why it is off (`commandOff`). Tones carry one meaning each:
/// `loss` (red) cannot be undone or puts real money at risk (Turn on live trading), `accent` (teal)
/// starts or resumes, `warning` (amber) pauses or ends live trading.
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

  /// How the card treats a finger that may still repeat the hold just before it.
  public enum AfterHold: Hashable, Sendable {
    /// Another command: it waits where that hold was, until the finger paused (`HoldGuard.allows`).
    case waits
    /// A command that undoes what that hold asked (Start, where Stop stood): it waits as `waits` does, but
    /// pressing on never gets through, only a pause does (`Tokens.Hold.repeatSeconds`).
    case waitsForAPause
    /// An answer to the question that hold opened: it waits only for a finger that lands where the
    /// hold had landed (`Tokens.Hold.samePlace`).
    case waitsAtTheFinger
    /// A tap on an answer that does no more than that hold asked ("Leave open" after Stop): it waits
    /// for nothing. A longer press where the hold had landed may be that hold again: it waits until the
    /// finger paused, however often it is pressed. Only a key, which has no short tap, gets through at
    /// the limit as for `waitsAtTheFinger`.
    case takesShortTap
  }

  let content: ActionCardContent
  let press: Press
  let phase: Phase
  let afterHold: AfterHold
  let action: () -> Void
  /// The screen writes the line itself (`commandLineBeside`).
  @Environment(\.commandLineShared) private var lineShared
  @Environment(\.isEnabled) private var enabled
  @Environment(\.commandNote) private var note
  @Environment(\.commandRest) private var rest
  @Environment(\.sharedMiss) private var sharedMiss
  @State private var missed: MissedPress?

  /// - Parameters:
  ///   - title: the command, as "Stop the bot".
  ///   - done: the title once the bot carried it out, as "Bot stopped".
  ///   - consequence: one line under the button on what it does, as "No new buys until you resume".
  ///   - symbol: the SF Symbol on the tile.
  ///   - glyph: the design's own drawing there, where SF Symbols has no match; `symbol` is then unused.
  ///   - tone: the tile's colour, by meaning (see the type's description).
  ///   - doneLine: the line under `done`; nil keeps `consequence`.
  ///   - doneLineOnceSent: `doneLine` replaces `consequence` as soon as the command is sent, for a
  ///     consequence that is over by then ("Next you choose …").
  ///   - busy: the title while loading, as "Stopping the bot"; nil keeps `title`.
  ///   - busyLine: the button's second line while loading; nil says it waits for the bot.
  ///   - compact: the short title of a small button in a header, which hugs its words and has no line
  ///     under it: VoiceOver and its question still say `title` and `consequence`, and the screen shows
  ///     under the header why a press was not carried out (`CommandNoteLine`).
  ///   - asks: the owner's check a tap opens, as "Face ID": the button's second line.
  ///   - afterHold: whether a finger that repeats the hold just before it may press this card.
  public init(
    _ title: Text, done: Text, consequence: Text, symbol: String = "", glyph: DesignGlyph? = nil, tone: Tone,
    press: Press = .tap, phase: Phase = .ready, doneLine: Text? = nil, doneLineOnceSent: Bool = false, busy: Text? = nil,
    busyLine: Text? = nil, compact: Text? = nil, asks: Text? = nil, afterHold: AfterHold = .waits,
    action: @escaping () -> Void
  ) {
    content = ActionCardContent(title: title, compact: compact, done: done, consequence: consequence, symbol: symbol,
      glyph: glyph, tone: tone, held: press != .tap, doneLine: doneLine ?? consequence, busy: busy ?? title,
      busyLine: busyLine ?? Text(ButtonText.waiting), doneLineOnceSent: doneLineOnceSent, asks: asks)
    self.press = press
    self.phase = phase
    self.afterHold = afterHold
    self.action = action
  }

  public var body: some View {
    VStack(spacing: Tokens.Buttons.lineGap) {
      Group {
        switch press {
        case .tap:
          ActionCardTap(content: content, phase: phase, spoken: spoken, afterHold: afterHold, miss: miss,
            action: action)
        case .hold(let seconds):
          ActionCardHold(content: content, phase: phase, seconds: seconds, spoken: spoken, afterHold: afterHold,
            miss: miss, action: action)
        }
      }
      // Sent, done or dimmed, the button still takes the touch and does nothing with it: one that
      // let it through gave a finger near its edge to the live button beside it.
      .background {
        Color.clear.contentShape(Rectangle()).onTapGesture {}.environment(\.isEnabled, true)
      }
      if !lineShared, content.compact == nil {
        let lines = content.lines(in: phase)
        CommandLine(text: lines.shown, done: lines.kept, misses: misses, missed: $missed)
        // The button's value already says it.
        .accessibilityHidden(true)
      }
    }
    .animation(Tokens.Motion.quick, value: phase)
    // The press after it counted: the line no longer says that one did not.
    .onChange(of: phase) { miss(nil) }
  }

  /// Says why a press did not count (nil: no longer), in the line under the button or in the group's
  /// one line. A small card has no line: the window's notice says it.
  private func miss(_ press: MissedPress?) {
    if Self.noticeSays(press, content) { return }
    if let sharedMiss { sharedMiss.wrappedValue = press } else { missed = press }
  }

  /// Gives a small card's missed press to the window's notice; false for a full card, whose line says it.
  static func noticeSays(_ press: MissedPress?, _ content: ActionCardContent) -> Bool {
    guard content.compact != nil else { return false }
    if let press { Container.shared.holdRefusals().report(.missed(press.reason)) }
    return true
  }

  /// The reasons a press on this button can be missed for.
  private var misses: [PressMiss] {
    (press == .tap ? [.movedTap] : [.movedHold]) + (afterHold == .takesShortTap ? [.long] : [])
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

  /// Runs `action` only while the card is ready. A sent or done card still gets the finger, the
  /// pointer, VoiceOver, Switch Control and the keyboard: this check, with `HoldCount.enabled` for
  /// a hold, is all that keeps it from sending again, so every way of acting goes through here.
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
  /// Where the card stands, for a hold meant for another card (`HoldGuard`).
  @State private var place = HoldPlace()
  /// The refused hold's amber fill is draining.
  @State private var refused = false
  /// The place refuses the hold going on (`HoldCount.refused`).
  @State private var misplaced = false
  @State private var refusalNotice = Container.shared.holdRefusals()
  let content: ActionCardContent
  let phase: ActionCard.Phase
  let seconds: Double
  let spoken: Text
  let afterHold: ActionCard.AfterHold
  /// Says why a hold did not count.
  let miss: (MissedPress) -> Void
  let action: () -> Void

  var body: some View {
    ActionCardFace(content: content, phase: phase, pressed: holding, progress: progress, refused: refused)
      .modifier(RefusedShake(refusals: refusals))
      // The small button is drawn less tall than a finger needs.
      .modifier(CompactReach(compact: content.compact != nil))
      // Dimmed or waiting, the card keeps the finger: only the look and VoiceOver know it is off.
      .environment(\.isEnabled, enabled)
      .holdPress(count)
      .environment(\.isEnabled, true)
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place.moved(to: $0) }
      .onAppear { place.appeared() }
      .onDisappear { place.vanished() }
      .watchesFingers(for: place)
      .onChange(of: enabled && phase == .ready) {
        place.settle()
        count.switched()
      }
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
  /// then waits for the screen's new phase). A hold meant for another card (`HoldGuard`) runs no
  /// fill; held to its end the card shakes, so the person knows that nothing was sent.
  private var count: HoldCount {
    HoldCount(seconds: seconds, enabled: enabled && phase == .ready, progress: $progress, holding: $holding,
      refused: $misplaced, accepts: { place.allows(afterHold) }, touched: { place.touched(down: $0, holding: true) },
      keyed: { place.keyed() }, keyTouched: { place.keyTouched() },
      ignored: { byPlace in
        refuse()
        if byPlace { miss(MissedPress(place, held: true)) }
      }, began: {
        began += 1
        holdOnDemo = onDemo
      }, action: {
        place.held()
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
  /// the window's notice says why where there is a `cause`, and the card is ready to hold again.
  private func refuse(_ cause: HoldRefusal.Cause? = nil) {
    refusals += 1
    refused = true
    if let cause { refusalNotice.report(cause) }
    RefusedShake.drain($progress, $refused)
  }
}

/// A small button is laid out as tall as a full touch target, so the frame its guard knows (`HoldPlace`)
/// holds every point that presses it; a full one already is.
private struct CompactReach: ViewModifier {
  let compact: Bool

  func body(content: Content) -> some View {
    if compact { content.touchTarget() } else { content }
  }
}

/// As much room as a small held card takes in its widest state, nothing drawn: a bar asks with it
/// whether the card fits before showing it there.
public struct CompactCardRoom: View {
  let title: Text
  let done: Text

  /// - Parameters:
  ///   - title: the card's `compact` title.
  ///   - done: its title once done.
  public init(_ title: Text, done: Text) {
    self.title = title
    self.done = done
  }

  public var body: some View {
    ActionCardFace(content: ActionCardContent(title: title, compact: title, done: done, consequence: title,
      symbol: Symbols.failure, tone: .loss, held: true, doneLine: title, busy: title, busyLine: title),
      phase: .ready, pressed: false, progress: 0)
      .fixedSize()
      .hidden()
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
