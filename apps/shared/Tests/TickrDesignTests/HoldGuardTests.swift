import Foundation
import Testing
@testable import TickrDesign

/// A repeated hold never acts on the card that came to stand under the finger.
@MainActor
@Suite struct HoldGuardTests {
  static let start = Date(timeIntervalSince1970: 1_700_000_000)
  static let place = CGRect(x: 0, y: 100, width: 300, height: 90)
  /// The window of a sheet over the held card.
  static let sheet = ObjectIdentifier(HoldGuardTests.self)
  private let close = UUID()
  private let other = UUID()

  private func at(_ seconds: Double) -> Date { Self.start.addingTimeInterval(seconds) }

  @Test("The held card that goes by itself starts the pause anew for the card that takes its place")
  func placeGivenAway() {
    let holds = HoldGuard()
    let gone = 30.0
    holds.held(close, in: Self.place, at: at(0))
    holds.vanished(close, at: at(gone))
    func allowed(_ seconds: Double) -> Bool {
      holds.allows(other, in: Self.place, placed: at(gone), since: at(gone), at: at(gone + seconds))
    }
    #expect(!allowed(Tokens.Hold.repeatSeconds - 0.1))
    #expect(allowed(Tokens.Hold.repeatSeconds))
  }

  @Test("Another card in the place of a finished hold waits until the finger paused there; the same card does not")
  func repeatedHold() {
    let holds = HoldGuard()
    holds.held(close, in: Self.place, at: at(0))
    let moved = Self.place.offsetBy(dx: 0, dy: Self.place.height - 1)
    let pause = Tokens.Hold.repeatSeconds
    #expect(!holds.allows(other, in: moved, placed: at(-9), since: at(-9), at: at(pause - 1)))
    #expect(holds.allows(close, in: Self.place, placed: at(-9), since: at(-9), at: at(pause - 1)))
    holds.touched(other, in: moved, down: true, at: at(pause - 1))
    #expect(!holds.allows(other, in: moved, placed: at(-9), since: at(-9), at: at(pause)),
      "repeated without a pause it stays refused")
    #expect(holds.allows(other, in: moved, placed: at(-9), since: at(-9), at: at(pause * 2 - 1)))
  }

  @Test("A card beside the place of a finished hold can be held at once")
  func anotherPlace() {
    let holds = HoldGuard()
    holds.held(close, in: Self.place, at: at(0))
    let below = Self.place.offsetBy(dx: 0, dy: Self.place.height + Tokens.Hold.touchReach + 1)
    #expect(holds.allows(other, in: below, placed: at(-9), since: at(-9), at: at(1)))
    holds.touched(other, in: below, down: true, at: at(2))
    #expect(holds.allows(other, in: Self.place, placed: at(-9), since: at(-9), at: at(Tokens.Hold.repeatSeconds)),
      "touched elsewhere")
  }

  @Test("Someone who keeps pressing gets through at the limit, counted from when the card stood there ready")
  func limit() {
    let holds = HoldGuard()
    holds.held(close, in: Self.place, at: at(0))
    let ready = 20.0
    let end = ready + Tokens.Hold.repeatLimitSeconds
    for second in stride(from: 1, to: end, by: 1) {
      if second > ready { #expect(!holds.allows(other, in: Self.place, placed: at(ready), since: at(ready), at: at(second))) }
      holds.touched(other, in: Self.place, down: true, at: at(second))
    }
    #expect(holds.allows(other, in: Self.place, placed: at(ready), since: at(ready), at: at(end)))
  }

  @Test("A card once pressed on purpose stays free: let go early, it can be held again at once")
  func freed() {
    let holds = HoldGuard()
    holds.held(close, in: Self.place, at: at(0))
    let paused = Tokens.Hold.repeatSeconds
    #expect(holds.allows(other, in: Self.place, placed: at(0), since: at(0), at: at(paused)))
    holds.touched(other, in: Self.place, down: true, at: at(paused))
    #expect(holds.allows(other, in: Self.place, placed: at(0), since: at(0), at: at(paused + 1)))
  }

  @Test("A card that came near the held place after the hold waits too: a touch in the gap reaches it")
  func gap() {
    let holds = HoldGuard()
    holds.held(close, in: Self.place, at: at(0))
    let near = Self.place.offsetBy(dx: 0, dy: Self.place.height + 6)
    #expect(!holds.allows(other, in: near, placed: at(1), since: at(1), at: at(2)), "it moved there")
    #expect(holds.allows(other, in: near, placed: at(-9), since: at(1), at: at(2)), "it always stood there")
  }

  @Test("The wait starts when the finger leaves, however long it stayed after the hold's end")
  func countsFromTheLift() {
    let holds = HoldGuard()
    let lift = Tokens.Hold.repeatLimitSeconds + 4
    holds.fingerLanded(at: at(-2))
    holds.held(close, in: Self.place, at: at(0))
    func allowed(_ seconds: Double) -> Bool {
      holds.allows(other, in: Self.place, placed: at(1), since: at(1), at: at(seconds))
    }
    #expect(!allowed(lift - 1), "the finger is still down")
    holds.fingerLifted(at: at(lift))
    #expect(!allowed(lift + Tokens.Hold.repeatSeconds - 1))
    #expect(allowed(lift + Tokens.Hold.repeatSeconds))
  }

  @Test("A card that slides under a finger still down waits from the lift, not from when the held card left")
  func cardRemovedUnderTheFinger() {
    let holds = HoldGuard()
    let (gone, lift) = (6.0, 9.0)
    holds.fingerLanded(at: at(-1))
    holds.touched(close, in: Self.place, down: true, at: at(-1))
    holds.held(close, in: Self.place, at: at(0))
    holds.touched(close, in: Self.place, down: false, at: at(gone))
    holds.vanished(close, at: at(gone))
    func allowed(_ seconds: Double) -> Bool {
      holds.allows(other, in: Self.place, placed: at(gone), since: at(gone), at: at(seconds))
    }
    #expect(!allowed(lift - 0.1))
    holds.fingerLifted(at: at(lift))
    #expect(!allowed(lift + 0.5))
    #expect(!allowed(lift + 2.8))
    #expect(allowed(lift + Tokens.Hold.repeatSeconds))
  }

  @Test("A touch the system took away ends with the next landing, which starts the wait")
  func cancelledTouch() {
    let holds = HoldGuard()
    holds.fingerLanded(at: at(-2))
    holds.held(close, in: Self.place, at: at(0))
    #expect(!holds.allows(other, in: Self.place, placed: at(1), since: at(1), at: at(20)))
    holds.fingerLanded(at: at(20))
    #expect(!holds.allows(other, in: Self.place, placed: at(1), since: at(1), at: at(21)))
    holds.fingerLifted(at: at(21))
    #expect(holds.allows(other, in: Self.place, placed: at(1), since: at(1), at: at(20 + Tokens.Hold.repeatSeconds)))
  }

  @Test("A hold let go early counts once its card left: the card that takes its place waits", arguments: [true, false])
  func letGoEarly(long: Bool) {
    let holds = HoldGuard()
    let up = long ? Tokens.Hold.shortTapSeconds + 0.1 : Tokens.Hold.shortTapSeconds - 0.1
    let gone = up + 1
    press(holds, from: 0, to: up)
    func allowed(_ seconds: Double) -> Bool {
      holds.allows(other, in: Self.place, placed: at(gone), since: at(gone), at: at(gone + seconds))
    }
    #expect(holds.allows(other, in: Self.place, placed: at(-9), since: at(-9), at: at(gone)), "its card is still there")
    holds.vanished(close, at: at(gone))
    #expect(allowed(Tokens.Hold.repeatSeconds - 0.1) == !long)
    #expect(allowed(Tokens.Hold.repeatSeconds))
  }

  @Test("A hold let go early no longer counts when its card leaves long after, or left by a scroll")
  func letGoLongAgo() {
    let holds = HoldGuard()
    press(holds, from: 0, to: 1)
    let gone = 1 + Tokens.Hold.repeatSeconds
    holds.vanished(close, at: at(gone))
    #expect(holds.allows(other, in: Self.place, placed: at(gone), since: at(gone), at: at(gone + 1)))
    press(holds, from: 20, to: 21, dragging: true)
    holds.vanished(close, at: at(22))
    #expect(holds.allows(other, in: Self.place, placed: at(22), since: at(22), at: at(23)))
  }

  /// A finger on `close` that lifts before its hold ends.
  private func press(_ holds: HoldGuard, from down: Double, to up: Double, dragging: Bool = false) {
    let point = CGPoint(x: Self.place.midX, y: Self.place.midY)
    holds.fingerLanded(at: at(down), on: point)
    holds.touched(close, in: Self.place, down: true, at: at(down))
    if dragging { holds.fingerMoved(to: CGPoint(x: point.x, y: point.y + Tokens.Hold.slop + 1), at: at(down + 0.1)) }
    holds.touched(close, in: Self.place, down: false, at: at(up))
    holds.fingerLifted(at: at(up))
  }

  @Test("A card that leaves under the finger counts as held; one that leaves untouched does not")
  func vanishes() {
    let holds = HoldGuard()
    func allowed(_ seconds: Double) -> Bool {
      holds.allows(other, in: Self.place, placed: at(1), since: at(1), at: at(seconds))
    }
    holds.vanished(close, at: at(1))
    #expect(allowed(2))
    holds.fingerLanded(at: at(3))
    holds.touched(close, in: Self.place, down: true, at: at(3))
    holds.vanished(other, at: at(4))
    #expect(allowed(4))
    holds.vanished(close, at: at(4))
    holds.fingerLifted(at: at(5))
    #expect(!allowed(6))
    #expect(allowed(5 + Tokens.Hold.repeatSeconds))
  }

  @Test("A sheet's answer on the held place waits for a pause or the limit; one beside it counts at once")
  func alertAnswer() {
    let holds = HoldGuard(sharesScreen: true)
    let pause = Tokens.Hold.repeatSeconds
    let point = CGPoint(x: 40, y: 140)
    #expect(!holds.repeatsHold(over: Self.sheet, at: at(-3)), "nothing was held")
    func tap(_ seconds: Double, _ point: CGPoint) -> Bool {
      holds.fingerLanded(at: at(seconds), on: point)
      holds.fingerLifted(at: at(seconds + 0.1))
      return holds.repeatsHold(over: Self.sheet, at: at(seconds + 0.1))
    }
    holds.fingerLanded(at: at(-2), on: point)
    holds.held(close, in: Self.place, at: at(0))
    holds.fingerLifted(at: at(1))
    let away = Tokens.Hold.samePlace + 1
    #expect(!tap(1.8, CGPoint(x: point.x + away, y: point.y)), "another answer over the same card is meant")
    #expect(!tap(1.8, CGPoint(x: point.x, y: point.y + away)))
    for second in [1.9, 4.8, 6.9] {
      #expect(tap(second, CGPoint(x: point.x + 30, y: point.y - 10)), "each try starts the pause anew")
    }
    #expect(!tap(1.1 + Tokens.Hold.repeatLimitSeconds, point), "whoever keeps choosing it gets through")
    for (wait, repeats) in [(pause - 0.1, true), (pause, false)] {
      holds.fingerLanded(at: at(19), on: point)
      holds.held(close, in: Self.place, at: at(20))
      holds.fingerLifted(at: at(21))
      #expect(tap(21 + wait, point) == repeats, "after the pause it is meant")
    }
  }

  @Test("A sheet's answer by a key right after the hold repeats it; after the pause it is meant")
  func alertAnswerByKey() {
    let holds = HoldGuard(sharesScreen: true)
    holds.held(close, in: Self.place, at: at(0))
    #expect(holds.repeatsHold(over: Self.sheet, at: at(1)))
    holds.fingerLanded(at: at(2), on: CGPoint(x: 40, y: 140))
    #expect(!holds.repeatsHold(over: Self.sheet, at: at(2)), "a finger does not repeat a key")
    holds.fingerLifted(at: at(2))
    holds.held(close, in: Self.place, at: at(3))
    #expect(holds.repeatsHold(over: Self.sheet, at: at(4)))
    #expect(!holds.repeatsHold(over: Self.sheet, at: at(4 + Tokens.Hold.repeatSeconds)))
  }

  @Test("After a touch the system took away an answer by a key still gets through: after the pause, or at the limit")
  func alertAnswerByKeyAfterACancel() {
    let (pause, limit) = (Tokens.Hold.repeatSeconds, Tokens.Hold.repeatLimitSeconds)
    func cancelledHold() -> HoldGuard {
      let holds = HoldGuard(sharesScreen: true)
      holds.fingerLanded(at: at(-2), on: CGPoint(x: 40, y: 140))
      holds.held(close, in: Self.place, at: at(0))
      holds.fingerCancelled()
      return holds
    }
    let paused = cancelledHold()
    #expect(paused.repeatsHold(over: Self.sheet, at: at(1)))
    #expect(!paused.repeatsHold(over: Self.sheet, at: at(1 + pause)))
    let pressing = cancelledHold()
    #expect(pressing.repeatsHold(over: Self.sheet, at: at(3)))
    #expect(pressing.repeatsHold(over: Self.sheet, at: at(limit - 0.1)))
    #expect(!pressing.repeatsHold(over: Self.sheet, at: at(limit)))
  }

  @Test("A card that leaves after the system took the touch away was not held: the next card is free")
  func vanishesAfterACancel() {
    let holds = HoldGuard()
    holds.fingerLanded(at: at(0))
    holds.touched(close, in: Self.place, down: true, at: at(0))
    holds.fingerCancelled()
    holds.vanished(close, at: at(1))
    holds.fingerLanded(at: at(3))
    #expect(holds.allows(other, in: Self.place, placed: at(1), since: at(1), at: at(3)))
  }

  @Test("A hold in one window says nothing about a card at the same frame of another")
  func anotherWindow() {
    let holds = HoldGuard()
    let (first, second) = (HoldPlace(), HoldPlace())
    let (panel, main) = (ObjectIdentifier(first), ObjectIdentifier(second))
    func allowed(_ window: ObjectIdentifier, _ seconds: Double) -> Bool {
      holds.allows(other, in: Self.place, of: window, placed: at(-9), since: at(-9), at: at(seconds))
    }
    let paused = Tokens.Hold.repeatSeconds
    holds.held(close, in: Self.place, of: panel, at: at(0))
    #expect(allowed(main, 1))
    #expect(!allowed(panel, 1))
    holds.touched(other, in: Self.place, of: main, down: true, at: at(paused - 1))
    #expect(allowed(panel, paused), "a touch in the other window does not extend the wait")
  }
}
