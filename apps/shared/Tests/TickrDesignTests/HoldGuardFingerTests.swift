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
    scrolled.fingerMoved(to: CGPoint(x: point.x, y: point.y + Tokens.Hold.slop + 1))
    #expect(scrolled.movedByPerson(at: at(1)))
    scrolled.fingerLifted(at: at(1.1))
    for tick in 56...100 { #expect(scrolled.movedByPerson(at: at(Double(tick) / 50)), "it glides on") }
    #expect(!scrolled.tapped(at: at(1.2)), "a scroll brings no other card")
    #expect(!scrolled.movedByPerson(at: at(2.2)), "a jump just after the scroll ended")
    let wheel = HoldGuard()
    wheel.scrolled(at: at(0))
    #expect(wheel.movedByPerson(at: at(Tokens.Hold.glideSeconds / 2)))
    #expect(!wheel.movedByPerson(at: at(1)))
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
}
