import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

/// The button library's action card and hold policy.
@MainActor
@Suite struct ActionCardTests {
  @Test("Only a card that must be held, and can be now, shows HOLD")
  func pressTag() {
    let text = Text(ButtonText.hold)
    let held = ActionCard(text, done: text, consequence: text, symbol: Symbols.passed, tone: .accent,
      press: .hold(seconds: Tokens.Hold.startSeconds)) {}
    let tapped = ActionCard(text, done: text, consequence: text, symbol: Symbols.passed, tone: .warning) {}
    #expect(held.content.showsHold(in: .ready))
    #expect(!held.content.showsHold(in: .loading) && !held.content.showsHold(in: .done))
    #expect(!tapped.content.showsHold(in: .ready))
  }

  /// A card that shrank once pressed brought the card below it under the finger that repeats the hold.
  @Test("A card keeps its height from the press to the result, at every text size",
    arguments: [DynamicTypeSize.large, .xxxLarge, .accessibility3])
  func keepsItsHeight(_ size: DynamicTypeSize) {
    let long = Text(verbatim: "Sells 1,240 shares at market, and its stop is cancelled first at the broker")
    let short = Text(ButtonText.waiting)
    let heights = ActionCard.Phase.allCases.map { phase in
      let card = ActionCard(short, done: short, consequence: long, symbol: Symbols.passed, tone: .loss,
        press: .hold(seconds: Tokens.Hold.closeSeconds), phase: phase, doneLine: short, busy: short) {}
      let renderer = ImageRenderer(content: card.frame(width: 300).dynamicTypeSize(size))
      return renderer.cgImage?.height ?? 0
    }
    #expect(heights.allSatisfy { $0 > 0 && $0 == heights[0] }, "\(heights)")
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

  /// The tile's symbol is a graphic: 3:1 against its fill (WCAG 1.4.11).
  @Test("The tile's ink reads on every action tone's fill in both appearances",
    arguments: PaletteContrastTests.Appearance.allCases)
  func tileContrast(_ appearance: PaletteContrastTests.Appearance) {
    let ink = PaletteContrastTests.RGB(Swatch.onActionTile, appearance)
    let fills: [(String, Swatch)] = [("accent", .accent), ("warning", .warning), ("loss", .loss), ("highlight", .highlight)]
    for (name, fill) in fills {
      let ratio = PaletteContrastTests.ratio(ink, PaletteContrastTests.RGB(fill, appearance))
      #expect(ratio >= Self.graphicMinimum, "\(appearance.rawValue) \(name): \(ratio)")
    }
  }

  /// WCAG non-text contrast.
  static let graphicMinimum = 3.0
}
