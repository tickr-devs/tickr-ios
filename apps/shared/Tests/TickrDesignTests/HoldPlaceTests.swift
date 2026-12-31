import CoreGraphics
import FactoryTesting
import Foundation
import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

/// Which presses a card on the screen takes, by where and when the finger landed.
@MainActor
@Suite(.container) struct HoldPlaceTests {
  static let start = Date(timeIntervalSince1970: 1_700_000_000)
  static let frame = CGRect(x: 0, y: 200, width: 300, height: 90)
  /// A point on the card, from its top left corner.
  static let onCard = CGPoint(x: 40, y: 45)
  /// When the presses come: long after the card did.
  static let later = 10.0

  private var holds: HoldGuard { Container.shared.holdGuard() }

  private func at(_ seconds: Double) -> Date { Self.start.addingTimeInterval(seconds) }

  /// A card that stands in `frame` since `seconds`.
  private func card(in frame: CGRect = Self.frame, since seconds: Double = 0) -> HoldPlace {
    let place = HoldPlace()
    place.local = { [weak place] point in
      place.map { CGPoint(x: point.x - $0.frame.minX, y: point.y - $0.frame.minY) }
    }
    place.moved(to: frame, at: at(seconds))
    place.appeared(at: at(seconds))
    return place
  }

  private func point(_ offset: CGPoint = Self.onCard, in frame: CGRect = Self.frame) -> CGPoint {
    CGPoint(x: frame.minX + offset.x, y: frame.minY + offset.y)
  }

  @Test("A card that came without a tap takes no press until the time to aim has passed; after a tap it settles first")
  func came() {
    let alone = card()
    #expect(!alone.allows(at: at(Tokens.Hold.settleSeconds)))
    #expect(!alone.allows(.takesShortTap, at: at(0)))
    #expect(!alone.allows(.takesShortTap, at: at(Tokens.Hold.settleSeconds)), "a key is no tap")
    holds.fingerLanded(at: at(Tokens.Hold.settleSeconds), on: point())
    #expect(alone.allows(.takesShortTap, at: at(Tokens.Hold.settleSeconds)))
    holds.fingerLifted(at: at(Tokens.Hold.settleSeconds))
    #expect(alone.allows(at: at(Tokens.Hold.aimSeconds)))
    holds.fingerLanded(at: at(Self.later), on: .zero)
    holds.fingerLifted(at: at(Self.later + 0.1))
    let opened = card(since: Self.later + 0.2)
    #expect(opened.allows(at: at(Self.later + 0.2 + Tokens.Hold.settleSeconds)))
  }

  @Test("A press is judged by where and when the finger landed, not by when the card learns of it")
  func landing() {
    let place = card()
    holds.fingerLanded(at: at(Tokens.Hold.aimSeconds - 0.1), on: point())
    #expect(!place.allows(at: at(Tokens.Hold.aimSeconds + 0.1)))
    holds.fingerLanded(at: at(Self.later), on: point())
    #expect(place.allows(at: at(Self.later + 0.1)))
    let gap = CGPoint(x: Self.onCard.x, y: Self.frame.height + 3)
    holds.fingerLanded(at: at(Self.later + 1), on: point(gap))
    #expect(!place.allows(at: at(Self.later + 1)) && !place.allows(.takesShortTap, at: at(Self.later + 1)))
  }

  @Test("A card that slid under a finger already down refuses it; one that only moved under it does not")
  func movedAfterTheLanding() {
    let place = card()
    let jump = Self.frame.offsetBy(dx: 0, dy: -28)
    holds.fingerLanded(at: at(Self.later), on: point())
    place.moved(to: jump, at: at(Self.later + 0.1))
    #expect(place.allows(at: at(Self.later + 0.2)), "it stood under the finger before too")
    let below = card(in: Self.frame.offsetBy(dx: 0, dy: Self.frame.height))
    below.moved(to: Self.frame, at: at(Self.later + 0.1))
    #expect(!below.allows(at: at(Self.later + 0.2)))
  }

  @Test("A key, and a finger beside one that rests elsewhere, are not judged by the other landing")
  func otherLanding() {
    let place = card()
    holds.fingerLanded(at: at(Self.later), on: .zero)
    #expect(!place.allows(at: at(Self.later + 0.1)))
    place.keyed(at: at(Self.later + 0.2))
    #expect(place.allows(at: at(Self.later + 0.2)), "the pointer is still down elsewhere")
    holds.fingerLanded(at: at(Self.later + 1), on: point(), finger: ObjectIdentifier(place), beside: true)
    #expect(place.allows(at: at(Self.later + 1.1)))
  }

  @Test("An answer over the place of the hold before it waits only for a finger near where that hold landed")
  func answers() {
    let asked = card()
    holds.fingerLanded(at: at(Self.later), on: point())
    #expect(asked.allows(at: at(Self.later)))
    asked.held(at: at(Self.later + 1))
    holds.fingerLifted(at: at(Self.later + 1.1))
    asked.vanished(at: at(Self.later + 1.1))
    let answer = card(since: Self.later + 1.2)
    let far = CGPoint(x: Self.onCard.x + Tokens.Hold.samePlace + 1, y: Self.onCard.y)
    let press = at(Self.later + 1.2 + Tokens.Hold.settleSeconds)
    holds.fingerLanded(at: press, on: point())
    #expect(!answer.allows(at: press) && !answer.allows(.waitsAtTheFinger, at: press))
    #expect(answer.allows(.takesShortTap, at: press))
    let held = press.addingTimeInterval(Tokens.Hold.shortTapSeconds)
    #expect(!answer.allows(.takesShortTap, at: held), "the hold again, not a tap")
    holds.fingerLanded(at: press, on: point(far))
    #expect(answer.allows(.waitsAtTheFinger, at: press) && !answer.allows(at: press))
    #expect(answer.allows(.takesShortTap, at: held), "a long press elsewhere on the card is meant")
    answer.keyed(at: held)
    #expect(!answer.allows(.takesShortTap, at: held), "a key right after the hold may be the hold again")
  }

  /// The count of a press on `place`, told as its card tells it, at `seconds`.
  private func count(_ place: HoldPlace, at seconds: Double, began: @escaping () -> Void = {}) -> HoldCount {
    let now = at(seconds)
    return HoldCount(seconds: Tokens.Hold.startSeconds, progress: .constant(0), holding: .constant(false),
      accepts: { place.allows(.waitsForAPause, at: now) },
      touched: { place.touched(down: $0, holding: true, at: now) }, keyed: { place.keyed(at: now) },
      keyTouched: { place.keyTouched(at: now) }, began: began, action: {})
  }

  @Test("A key leaves no finger on its card: one that lands elsewhere holds nothing there, not even over the key's end")
  func keyIsNoFinger() {
    let elsewhere = CGPoint(x: Self.onCard.x, y: Self.frame.maxY + 200)
    for lifts in [false, true] {
      let keyed = card(), next = card()
      count(keyed, at: Self.later).press(true, byKey: true)
      holds.fingerLanded(at: at(Self.later + 0.1), on: elsewhere)
      count(keyed, at: Self.later + 1).press(false, byKey: true)
      if lifts { holds.fingerLifted(at: at(Self.later + 1.1)) }
      keyed.vanished(at: at(Self.later + 1.8))
      next.keyed(at: at(Self.later + 2))
      #expect(next.allows(at: at(Self.later + 2)))
    }
  }

  @Test("Start where Stop was held takes no repeated press, however long it goes on, only one after a pause",
    arguments: [true, false])
  func startWhereStopWas(byKey: Bool) {
    let stop = card()
    var taken = 0
    /// One short press, as the card's gesture or its key tells it.
    func press(_ place: HoldPlace, at seconds: Double) {
      if !byKey { holds.fingerLanded(at: at(seconds), on: point()) }
      count(place, at: seconds) { taken += 1 }.press(true, byKey: byKey)
      count(place, at: seconds + 0.1).press(false, byKey: byKey)
      if !byKey { holds.fingerLifted(at: at(seconds + 0.1)) }
    }
    press(stop, at: Self.later)
    #expect(taken == 1)
    stop.held(at: at(Self.later + 0.1))
    stop.vanished(at: at(Self.later + 0.2))
    let start = card(since: Self.later + 0.2)
    let last = Self.later + Tokens.Hold.repeatLimitSeconds * 2
    for seconds in stride(from: Self.later + 1, through: last, by: 1) { press(start, at: seconds) }
    press(start, at: last + Tokens.Hold.repeatSeconds - 0.5)
    #expect(taken == 1, "none of them, nor one after too short a pause")
    press(start, at: last + Tokens.Hold.repeatSeconds * 2)
    #expect(taken == 2)
  }

  @Test("A press that did not count says why: a long one on an answer that takes a tap only, else the move")
  func missedReasons() {
    let place = card()
    let long = at(Self.later + Tokens.Hold.shortTapSeconds)
    holds.fingerLanded(at: at(Self.later), on: point())
    #expect(MissedPress(place, held: false, afterHold: .takesShortTap, at: long).reason == .long)
    #expect(MissedPress(place, held: false, afterHold: .takesShortTap, at: at(Self.later + 0.1)).reason == .movedTap)
    #expect(MissedPress(place, held: false, at: long).reason == .movedTap)
    #expect(MissedPress(place, held: true, at: long).reason == .movedHold)
    place.keyed(at: long)
    #expect(MissedPress(place, held: false, afterHold: .takesShortTap, at: long).reason == .movedTap, "a key has no length")
  }

  @Test("On the Mac an answer in a sheet, a window of its own, is judged by where on the screen the hold had landed")
  func answersInASheet() {
    Container.shared.holdGuard.register { HoldGuard(sharesScreen: true) }
    let asked = card()
    asked.window = ObjectIdentifier(asked)
    holds.fingerLanded(at: at(Self.later), on: point())
    asked.held(at: at(Self.later + 1))
    holds.fingerLifted(at: at(Self.later + 1))
    let answer = card(since: Self.later + 1)
    answer.window = ObjectIdentifier(answer)
    let far = CGPoint(x: Self.onCard.x + Tokens.Hold.samePlace + 1, y: Self.onCard.y)
    let press = at(Self.later + 1 + Tokens.Hold.aimSeconds)
    let end = press.addingTimeInterval(Tokens.Hold.shortTapSeconds)
    holds.fingerLanded(at: press, on: point(far))
    #expect(answer.allows(.waitsAtTheFinger, at: press) && answer.allows(.takesShortTap, at: end))
    holds.fingerLanded(at: press, on: point())
    #expect(!answer.allows(.waitsAtTheFinger, at: press), "the hold again")
    #expect(answer.allows(.takesShortTap, at: press) && !answer.allows(.takesShortTap, at: end))
    let paused = end.addingTimeInterval(Tokens.Hold.repeatSeconds)
    holds.fingerLanded(at: paused, on: point())
    #expect(answer.allows(.waitsAtTheFinger, at: paused))
  }

  @Test("On the iPad an answer in a sheet, in the page's window but with frames of its own, is judged by the same landings")
  func answersInASheetOfTheSameWindow() {
    let asked = card()
    holds.fingerLanded(at: at(Self.later), on: point())
    asked.held(at: at(Self.later + 1))
    holds.fingerLifted(at: at(Self.later + 1))
    // Over the held card on the screen, elsewhere by the sheet's own measure.
    let answer = card(in: Self.frame.offsetBy(dx: 0, dy: 2 * Self.frame.height), since: Self.later + 1)
    answer.local = { CGPoint(x: $0.x - Self.frame.minX, y: $0.y - Self.frame.minY) }
    let far = CGPoint(x: Self.onCard.x + Tokens.Hold.samePlace + 1, y: Self.onCard.y)
    let press = at(Self.later + 1 + Tokens.Hold.aimSeconds)
    let end = press.addingTimeInterval(Tokens.Hold.shortTapSeconds)
    holds.fingerLanded(at: press, on: point(far))
    #expect(answer.allows(.waitsAtTheFinger, at: press) && answer.allows(.takesShortTap, at: end))
    holds.fingerLanded(at: press, on: point())
    #expect(!answer.allows(.waitsAtTheFinger, at: press), "the hold again")
    #expect(answer.allows(.takesShortTap, at: press) && !answer.allows(.takesShortTap, at: end))
    let paused = end.addingTimeInterval(Tokens.Hold.repeatSeconds)
    holds.fingerLanded(at: paused, on: point())
    #expect(answer.allows(.waitsAtTheFinger, at: paused))
    // An answer held once and not carried out is held again at once: it repeats no other card.
    answer.held(at: paused.addingTimeInterval(1))
    holds.fingerLifted(at: paused.addingTimeInterval(1))
    holds.fingerLanded(at: paused.addingTimeInterval(Tokens.Hold.aimSeconds), on: point())
    #expect(answer.allows(.waitsAtTheFinger, at: paused.addingTimeInterval(Tokens.Hold.aimSeconds)))
  }

  @Test("A finger that lands elsewhere before the card learns of its own does not take the press over; a gap stays a gap")
  func anotherFingerJustAfter() {
    let place = card()
    let (own, other) = (NSObject(), NSObject())
    holds.fingerLanded(at: at(Self.later), on: point(), finger: ObjectIdentifier(own))
    holds.fingerLanded(at: at(Self.later + 0.1), on: .zero, finger: ObjectIdentifier(other), beside: true)
    #expect(place.allows(at: at(Self.later + 0.15)))
    holds.fingerLeft(ObjectIdentifier(own), at: at(Self.later + 0.2))
    let gap = CGPoint(x: Self.onCard.x, y: Self.frame.height + 3)
    holds.fingerLanded(at: at(Self.later + 2), on: point(gap), finger: ObjectIdentifier(own), beside: true)
    #expect(!place.allows(at: at(Self.later + 2)))
  }
}
