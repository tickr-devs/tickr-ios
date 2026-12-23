import Foundation
import Testing
@testable import TickrDesign

/// A repeated hold never acts on the card that came to stand under the finger.
@Suite struct HoldGuardTests {
  static let start = Date(timeIntervalSince1970: 1_700_000_000)
  static let place = CGRect(x: 0, y: 100, width: 300, height: 90)
  private let close = UUID()
  private let other = UUID()

  private func at(_ seconds: Double) -> Date { Self.start.addingTimeInterval(seconds) }

  @Test("A card that just appeared or moved takes no hold until it settled")
  func settles() {
    let holds = HoldGuard()
    #expect(!holds.allows(close, in: Self.place, since: at(0), at: at(Tokens.Hold.settleSeconds / 2)))
    #expect(holds.allows(close, in: Self.place, since: at(0), at: at(Tokens.Hold.settleSeconds)))
  }

  @Test("Another card in the place of a finished hold waits until the finger paused there; the same card does not")
  func repeatedHold() {
    var holds = HoldGuard()
    holds.held(close, in: Self.place, at: at(0))
    let moved = Self.place.offsetBy(dx: 0, dy: Self.place.height - 1)
    let pause = Tokens.Hold.repeatSeconds
    #expect(!holds.allows(other, in: moved, since: at(-9), at: at(pause - 1)))
    #expect(holds.allows(close, in: Self.place, since: at(-9), at: at(pause - 1)))
    holds.touched(moved, at: at(pause - 1))
    #expect(!holds.allows(other, in: moved, since: at(-9), at: at(pause)), "repeated without a pause it stays refused")
    #expect(holds.allows(other, in: moved, since: at(-9), at: at(pause * 2 - 1)))
  }

  @Test("A card beside the place of a finished hold can be held at once")
  func anotherPlace() {
    var holds = HoldGuard()
    holds.held(close, in: Self.place, at: at(0))
    let below = Self.place.offsetBy(dx: 0, dy: Self.place.height + 8)
    #expect(holds.allows(other, in: below, since: at(-9), at: at(1)))
    holds.touched(below, at: at(2))
    #expect(holds.allows(other, in: Self.place, since: at(-9), at: at(Tokens.Hold.repeatSeconds)), "touched elsewhere")
  }
}
