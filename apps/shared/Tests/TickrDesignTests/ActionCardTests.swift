import FactoryTesting
import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

/// The button library's action card and hold policy.
@MainActor
@Suite struct ActionCardTests {
  @Test("Only a card that must be held says how in its second line; one on its way says what it waits for")
  func holdLine() {
    let text = Text(ButtonText.cancel)
    let held = ActionCard(text, done: text, consequence: text, symbol: Symbols.passed, tone: .accent,
      press: .hold(seconds: Tokens.Hold.startSeconds)) {}
    let tapped = ActionCard(text, done: text, consequence: text, symbol: Symbols.passed, tone: .warning) {}
    #expect(held.content.line(in: .ready, holding: false) != nil && held.content.line(in: .ready, holding: true) != nil)
    #expect(held.content.line(in: .loading, holding: false) != nil && tapped.content.line(in: .loading, holding: false) != nil)
    #expect(held.content.line(in: .done, holding: false) == nil)
    #expect(tapped.content.line(in: .ready, holding: true) == nil)
  }

  @Test("A tapped card names the check it asks for while ready; a held or a small one keeps its own line")
  func asksLine() {
    let text = Text(ButtonText.cancel)
    let check = Text(ButtonText.confirming)
    let waits = Text(ButtonText.waiting)
    func line(_ phase: ActionCard.Phase, held: Bool = false, small: Bool = false, holding: Bool = false) -> Text? {
      ActionCard(text, done: text, consequence: text, symbol: Symbols.passed, tone: .info,
        press: held ? .hold(seconds: Tokens.Hold.startSeconds) : .tap, busyLine: waits, compact: small ? text : nil,
        asks: check) {}.content.line(in: phase, holding: holding)?.text
    }
    #expect(line(.ready) == check)
    #expect(line(.loading) == waits && line(.done) == nil)
    #expect(line(.ready, held: true) == Text(ButtonText.hold))
    #expect(line(.ready, held: true, holding: true) == Text(ButtonText.keepHolding))
    #expect(line(.ready, small: true) == nil)
  }

  @Test("A card's drawing stands on its tile only while it is ready and not refused")
  func drawing() {
    let text = Text(ButtonText.cancel)
    let card = ActionCard(text, done: text, consequence: text, glyph: .place, tone: .info) {}
    #expect(card.content.drawing(in: .ready, refused: false) == .place)
    #expect(card.content.drawing(in: .ready, refused: true) == nil)
    #expect(card.content.drawing(in: .loading, refused: false) == nil && card.content.drawing(in: .done, refused: false) == nil)
  }

  /// How tall a card draws at `size`, in pixels, with the environment its place gives it.
  private func height(
    _ size: DynamicTypeSize, _ phase: ActionCard.Phase = .ready, note: String? = nil, kept: String? = nil,
    rest: CommandRest? = nil, onceSent: Bool = false
  ) -> Int {
    let long = Text(verbatim: "Sells 1,240 shares at market, and its stop is cancelled first at the broker")
    let short = Text(ButtonText.waiting)
    let card = ActionCard(short, done: short, consequence: long, symbol: Symbols.passed, tone: .loss,
      press: .hold(seconds: Tokens.Hold.closeSeconds), phase: phase, doneLine: short,
      doneLineOnceSent: onceSent, busy: short) {}
      .commandOff(rest != nil, rest)
      .environment(\.commandNote, note)
      .environment(\.commandNoteKept, kept)
    return ImageRenderer(content: card.frame(width: 300).dynamicTypeSize(size)).cgImage?.height ?? 0
  }

  /// A card that grew or shrank once pressed brought the card below it under the finger that
  /// repeats the hold.
  @Test("A card keeps its height from the press to the result, a refusal and a switch-off, at every text size",
    arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility3])
  func keepsItsHeight(_ size: DynamicTypeSize) {
    let ready = height(size)
    #expect(ready > 0)
    for phase in ActionCard.Phase.allCases {
      #expect(height(size, phase) == ready, "\(phase)")
      #expect(height(size, phase, onceSent: true) == ready, "\(phase), its done line from the send on")
    }
    let cause = String(localized: CommandRest.silent.text)
    #expect(height(size, note: cause, kept: cause) == ready, "a refusal in one line")
    #expect(height(size, kept: cause) == ready, "that refusal dropped")
    for rest in [CommandRest.noLink, .silent, .stopped, .pastDay, .stopping, .closing, .waits("ABCD")] {
      #expect(height(size, rest: rest) == ready, "\(rest)")
    }
    // A cause of several lines makes room once; the press that drops it gives none back.
    let long = Array(repeating: cause, count: 6).joined(separator: " ")
    let refused = height(size, note: long, kept: long)
    #expect(refused > ready)
    #expect(height(size, kept: long) == refused, "the long refusal dropped")
  }

  @Test("The line of a consequence that is over once sent gives way to the done line then, else at the end",
    arguments: [false, true])
  func doneLineOnceSent(_ onceSent: Bool) {
    let asks = Text(ButtonText.cancel)
    let after = Text(ButtonText.waiting)
    let content = ActionCard(asks, done: asks, consequence: asks, symbol: Symbols.passed, tone: .loss, doneLine: after,
      doneLineOnceSent: onceSent) {}.content
    for (phase, past) in [(ActionCard.Phase.ready, false), (.loading, onceSent), (.done, true)] {
      let lines = content.lines(in: phase)
      #expect(lines.shown == (past ? after : asks) && lines.kept == (past ? asks : after), "\(phase)")
    }
  }

  /// The header's small button has room for one or two words: held, "Keep holding" takes the title's
  /// place; its spinner alone says it waits, and no line widens it then.
  @Test("A compact card keeps its short title on its way and says how to press it only while ready")
  func compactWords() {
    let short = Text(ButtonText.cancel)
    let full = Text(ButtonText.waiting)
    let card = ActionCard(full, done: full, consequence: full, symbol: Symbols.passed, tone: .loss,
      press: .hold(seconds: Tokens.Hold.closeAllSeconds), compact: short) {}
    #expect(card.content.shownTitle(in: .ready, holding: false) == short)
    #expect(card.content.shownTitle(in: .ready, holding: true) == Text(ButtonText.keepHolding))
    #expect(card.content.shownTitle(in: .loading, holding: false) == short)
    #expect(card.content.shownTitle(in: .done, holding: false) == full)
    #expect(card.content.line(in: .ready, holding: false) != nil)
    #expect(card.content.line(in: .ready, holding: true) == nil)
    #expect(card.content.line(in: .loading, holding: false) == nil)
    #expect(card.content.title(in: .ready) == full, "VoiceOver keeps the whole title")
  }

  /// A sent or done card still gets every press, by finger, pointer, key or VoiceOver: it must not
  /// run its command again.
  @Test("Only a ready card runs its action", arguments: [ActionCard.Phase.ready, .loading, .done])
  func onlyReadyActs(_ phase: ActionCard.Phase) {
    var runs = 0
    ActionCard.act(phase) { runs += 1 }
    #expect(runs == (phase == .ready ? 1 : 0))
  }

  @Test("A tap acts once when it is meant for the card, and is refused when astray or not allowed")
  func tapDecision() {
    var runs = 0
    func tap(_ phase: ActionCard.Phase, stray: Bool, allowed: Bool) -> Bool {
      ActionCardTap.act(phase, stray: stray, allowed: { allowed }, { runs += 1 })
    }
    #expect(tap(.ready, stray: false, allowed: true))
    #expect(runs == 1)
    #expect(!tap(.ready, stray: true, allowed: true))
    #expect(!tap(.ready, stray: false, allowed: false))
    #expect(tap(.loading, stray: true, allowed: false), "nothing to refuse")
    #expect(tap(.done, stray: true, allowed: false), "nothing to refuse")
    #expect(runs == 1)
  }

  /// The tour can end by itself during a hold: the commands then go to the bot, not the demo day.
  @Test("A hold acts only on the destination it began on, and says why not", arguments: [false, true])
  func holdKeepsItsDestination(_ began: Bool) {
    var runs = 0
    #expect(ActionCard.actAfterHold(.ready, began: began, now: began) { runs += 1 } == nil)
    #expect(ActionCard.actAfterHold(.ready, began: began, now: !began) { runs += 1 } == .switched)
    #expect(ActionCard.actAfterHold(.ready, began: nil, now: began) { runs += 1 } == .switched)
    #expect(runs == 1)
  }

  /// A scene that never set `commandsOnDemo` (a new window, the menu bar panel left out): its
  /// hold cards refuse rather than guess the bot.
  @Test("A hold card in a scene that never said where commands go never acts")
  func unsetDestinationRefuses() {
    var runs = 0
    #expect(ActionCard.actAfterHold(.ready, began: nil, now: nil) { runs += 1 } == .unwired)
    #expect(ActionCard.actAfterHold(.ready, began: true, now: nil) { runs += 1 } == .unwired)
    #expect(runs == 0)
  }

  /// The screenshot aid never holds up a command to the bot: it fakes a refusal only when asked
  /// and only while the commands go to the demo day.
  @Test("A faked refusal touches only demo commands")
  func fakedRefusalIsDemoOnly() {
    #expect(ActionCard.fakesRefusal(true, onDemo: true))
    #expect(!ActionCard.fakesRefusal(true, onDemo: false))
    #expect(!ActionCard.fakesRefusal(true, onDemo: nil))
    #expect(!ActionCard.fakesRefusal(false, onDemo: true))
  }

  /// Each refusal has its own line, in English and Spanish (board HoldRefuse).
  @Test("A refused hold says why, a line per cause", arguments: [HoldRefusal.Cause.switched, .unwired])
  func refusalLines(_ cause: HoldRefusal.Cause) {
    #expect(!String(localized: ButtonText.refused(cause)).isEmpty)
    #expect(String(localized: ButtonText.refused(.switched)) != String(localized: ButtonText.refused(.unwired)))
  }

  /// The notice shows the latest refusal; an older one's time running out leaves a newer one.
  @Test("The refusal notice keeps the newest refusal")
  func refusalsKeepTheNewest() {
    let refusals = HoldRefusals()
    refusals.report(.switched)
    let first = refusals.shown
    refusals.report(.unwired)
    if let first { refusals.dismiss(first) }
    #expect(refusals.shown?.cause == .unwired)
    if let shown = refusals.shown { refusals.dismiss(shown) }
    #expect(refusals.shown == nil)
  }

  @Test("Holds grow with what a command risks: start, then stop and close, then close all and live on")
  func holdOrder() {
    #expect(Tokens.Hold.startSeconds < Tokens.Hold.stopSeconds)
    #expect(Tokens.Hold.stopSeconds == Tokens.Hold.closeSeconds)
    #expect(Tokens.Hold.closeSeconds < Tokens.Hold.closeAllSeconds)
    #expect(Tokens.Hold.closeAllSeconds == Tokens.Hold.liveOnSeconds)
    #expect(Tokens.Hold.rollbackSeconds < Tokens.Hold.startSeconds)
  }
}

/// Where a card says that a press did not count.
@MainActor
@Suite(.container) struct MissedPressPlaceTests {
  private func content(compact: Text?) -> ActionCardContent {
    let words = Text(ButtonText.waiting)
    return ActionCard(words, done: words, consequence: words, symbol: Symbols.failure, tone: .loss,
      press: .hold(seconds: Tokens.Hold.closeAllSeconds), compact: compact) {}.content
  }

  @Test("A small card, which has no line, says it in the window's notice")
  func smallCard() {
    let refusals = Container.shared.holdRefusals()
    let small = content(compact: Text(ButtonText.cancel))
    #expect(ActionCard.noticeSays(nil, small) && refusals.shown == nil, "nothing to say yet")
    #expect(ActionCard.noticeSays(MissedPress(HoldPlace(), held: true), small))
    #expect(refusals.shown?.cause == .missed(.movedHold))
  }

  @Test("A full card says it in its own line, never in the notice")
  func fullCard() {
    #expect(!ActionCard.noticeSays(MissedPress(HoldPlace(), held: true), content(compact: nil)))
    #expect(Container.shared.holdRefusals().shown == nil)
  }
}
