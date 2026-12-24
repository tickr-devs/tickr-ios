import CoreGraphics
import Foundation
import Testing
@testable import TickrDesign

/// What the guard knows of the finger: where it landed, and whether it moves the page.
@MainActor
@Suite struct HoldGuardFingerTests {
  static let start = Date(timeIntervalSince1970: 1_700_000_000)

  private func at(_ seconds: Double) -> Date { Self.start.addingTimeInterval(seconds) }

  @Test("A person's scroll and tap move the cards by hand, also while the scroll glides on; a jump does not")
  func whoMoves() {
    let point = CGPoint(x: 40, y: 140)
    let jumped = HoldGuard()
    #expect(!jumped.movedByPerson(at: at(0)), "nobody touched anything")
    jumped.fingerLanded(at: at(1), on: point)
    #expect(!jumped.movedByPerson(at: at(2)), "under a finger that rests")
    jumped.fingerLifted(at: at(3))
    #expect(!jumped.movedByPerson(at: at(3.1)), "after a hold let go")
    let tapped = HoldGuard()
    tapped.fingerLanded(at: at(0), on: point)
    tapped.fingerLifted(at: at(0.1))
    #expect(tapped.movedByPerson(at: at(0.3)) && tapped.tapped(at: at(0.3)))
    #expect(!tapped.movedByPerson(at: at(2)))
    let scrolled = HoldGuard()
    scrolled.fingerLanded(at: at(0), on: point)
    let away = Tokens.Hold.slop + 1
    scrolled.fingerMoved(to: CGPoint(x: point.x, y: point.y + away), at: at(1))
    #expect(scrolled.movedByPerson(at: at(1.02)))
    scrolled.fingerLifted(at: at(1.1))
    for tick in 56...100 { #expect(scrolled.movedByPerson(at: at(Double(tick) / 50)), "it glides on") }
    #expect(!scrolled.tapped(at: at(1.2)), "a scroll brings no other card")
    #expect(!scrolled.movedByPerson(at: at(2.2)), "a jump just after the scroll ended")
    let wheel = HoldGuard()
    wheel.scrolled(at: at(0))
    #expect(wheel.movedByPerson(at: at(Tokens.Hold.glideSeconds / 2)))
    #expect(!wheel.movedByPerson(at: at(1)))
  }

  @Test("A page that jumps under a finger that scrolled and now rests, or that draws along a chart, moves by itself")
  func jumpsUnderAFinger() {
    let point = CGPoint(x: 40, y: 140)
    let away = Tokens.Hold.slop + 1
    let resting = HoldGuard()
    resting.fingerLanded(at: at(0), on: point)
    resting.fingerMoved(to: CGPoint(x: point.x, y: point.y + away), at: at(0.5))
    let shift = Tokens.Hold.scrollStep / 4
    for (tick, y) in [shift, -shift, shift].enumerated() {
      resting.fingerMoved(to: CGPoint(x: point.x, y: point.y + away + y), at: at(1.97 + Double(tick) / 100))
    }
    #expect(!resting.movedByPerson(at: at(2)), "the small shifts of a finger that rests")
    resting.fingerLifted(at: at(3))
    #expect(resting.movedByPerson(at: at(3.05)), "a page let go beyond its end springs back")
    let sideways = HoldGuard()
    sideways.fingerLanded(at: at(0), on: point)
    sideways.fingerMoved(to: CGPoint(x: point.x + away, y: point.y), at: at(1))
    #expect(!sideways.movedByPerson(at: at(1)))
    sideways.fingerMoved(to: CGPoint(x: point.x + away * 2, y: point.y + Tokens.Hold.scrollStep), at: at(2))
    #expect(sideways.movedByPerson(at: at(2)), "a scroll drawn aslant")
    let cancelled = HoldGuard()
    cancelled.fingerLanded(at: at(0), on: point)
    cancelled.fingerMoved(to: CGPoint(x: point.x, y: point.y + away), at: at(1))
    cancelled.fingerCancelled()
    #expect(!cancelled.movedByPerson(at: at(1.05)))
  }

  @Test("A key pressed after a click, or while a finger is down, has no place; the next finger has its own")
  func keyAfterClick() {
    let holds = HoldGuard()
    let point = CGPoint(x: 40, y: 140)
    holds.fingerLanded(at: at(0), on: point)
    holds.keyPressed(at: at(0.2))
    #expect(holds.finger(at: at(0.2)) == nil)
    holds.fingerLifted(at: at(0.3))
    #expect(holds.finger(at: at(0.4)) == nil)
    holds.fingerLanded(at: at(1), on: point)
    #expect(holds.finger(at: at(1.1))?.point == point)
  }

  @Test("A finger that lands beside a resting one presses where it landed, and neither counts as a scroll")
  func besideARestingFinger() {
    let holds = HoldGuard()
    let (thumb, finger) = (NSObject(), NSObject())
    let rest = CGPoint(x: 10, y: 700)
    let point = CGPoint(x: 200, y: 140)
    holds.fingerLanded(at: at(0), on: rest, finger: ObjectIdentifier(thumb))
    holds.fingerLanded(at: at(5), on: point, finger: ObjectIdentifier(finger), beside: true)
    holds.fingerMoved(to: rest, finger: ObjectIdentifier(thumb), at: at(5.1))
    #expect(!holds.movedByPerson(at: at(5.1)))
    #expect(holds.finger(at: at(5.2))?.point == point && holds.finger(at: at(5.2))?.at == at(5))
  }

  @Test("The finger's place is known while it is down and just after a tap, never for a key or a cancelled touch")
  func fingerPlace() throws {
    let holds = HoldGuard()
    let point = CGPoint(x: 40, y: 140)
    #expect(holds.finger(at: at(0)) == nil)
    holds.fingerLanded(at: at(1), on: point)
    let resting = try #require(holds.finger(at: at(9)))
    #expect(resting.point == point && resting.at == at(1), "the press began as it landed")
    holds.fingerLifted(at: at(10))
    #expect(holds.finger(at: at(10.1))?.point == point)
    #expect(holds.finger(at: at(12)) == nil)
    holds.fingerLanded(at: at(13), on: point)
    holds.fingerCancelled()
    #expect(holds.finger(at: at(13.1)) == nil)
  }

  @Test("An answer is away from the hold before it by where both fingers landed, not by the cards")
  func answerAwayFromHold() {
    let holds = HoldGuard()
    let from = CGPoint(x: 200, y: 600)
    holds.fingerLanded(at: at(-1), on: from)
    holds.held(UUID(), in: CGRect(x: 0, y: 560, width: 400, height: 80), at: at(0))
    #expect(!holds.landedAwayFromHold(holds.finger(at: at(-1))), "the finger of the hold itself")
    holds.fingerLifted(at: at(0.2))
    holds.fingerLanded(at: at(1), on: CGPoint(x: from.x, y: from.y - Tokens.Hold.samePlace))
    #expect(!holds.landedAwayFromHold(holds.finger(at: at(1))))
    holds.fingerLanded(at: at(2), on: CGPoint(x: from.x, y: from.y - Tokens.Hold.samePlace - 1))
    #expect(holds.landedAwayFromHold(holds.finger(at: at(2))))
    holds.fingerCancelled()
    #expect(!holds.landedAwayFromHold(holds.finger(at: at(2))), "no place is known")
  }

  @Test("The place of a hold is where its own finger landed, whatever another finger did meanwhile")
  func anotherFingerDuringTheHold() {
    let holds = HoldGuard()
    let (card, thumb, finger) = (UUID(), NSObject(), NSObject())
    let frame = CGRect(x: 0, y: 560, width: 400, height: 80)
    let from = CGPoint(x: 200, y: 600)
    holds.fingerLanded(at: at(0), on: from, finger: ObjectIdentifier(finger))
    holds.touched(card, in: frame, down: true, at: at(0.1))
    holds.fingerLanded(at: at(0.5), on: .zero, finger: ObjectIdentifier(thumb), beside: true)
    holds.held(card, in: frame, at: at(1))
    holds.fingerLifted(at: at(1.2))
    holds.fingerLanded(at: at(2), on: from)
    #expect(!holds.landedAwayFromHold(holds.finger(at: at(2))))
    holds.fingerLanded(at: at(3), on: .zero)
    #expect(holds.landedAwayFromHold(holds.finger(at: at(3))))
  }

  @Test("A hold by a key has no place, also after a finger touched its card or while it rests there")
  func keyHoldAfterATouch() {
    let (card, point) = (UUID(), CGPoint(x: 200, y: 600))
    let frame = CGRect(x: 0, y: 560, width: 400, height: 80)
    for lifts in [true, false] {
      let holds = HoldGuard(sharesScreen: true)
      holds.fingerLanded(at: at(0), on: point)
      holds.touched(card, in: frame, down: true, at: at(0))
      if lifts { holds.fingerLifted(at: at(0.1)) }
      holds.keyPressed(on: card, at: at(1))
      holds.held(card, in: frame, at: at(2))
      holds.fingerLanded(at: at(3), on: .zero)
      #expect(!holds.landedAwayFromHold(holds.finger(at: at(3))))
      holds.fingerLanded(at: at(3.5), on: point)
      #expect(!holds.repeatsHold(over: ObjectIdentifier(HoldGuard.self), at: at(3.6)), "a click repeats no key")
    }
  }
}
