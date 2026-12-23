import CoreGraphics
import Foundation
import Testing
@testable import TickrDesign

/// A press acts only on the card that stood under the finger while the person aimed.
@Suite struct CardAimTests {
  static let start = Date(timeIntervalSince1970: 1_700_000_000)
  static let frame = CGRect(x: 0, y: 200, width: 300, height: 90)

  private func at(_ seconds: Double) -> Date { Self.start.addingTimeInterval(seconds) }

  @Test("After the page jumped a card takes a press only where it stood before too")
  func jump() {
    var aim = CardAim()
    let before = Self.frame.offsetBy(dx: 0, dy: -28)
    aim.changed(from: before, byPerson: false, at: at(0))
    let slidUnder = CGPoint(x: 40, y: Self.frame.maxY - 4)
    let stayed = CGPoint(x: 40, y: Self.frame.minY + 4)
    #expect(!aim.takes(slidUnder, in: Self.frame, at: at(Tokens.Hold.aimSeconds - 0.1)))
    #expect(aim.takes(stayed, in: Self.frame, at: at(0.1)), "the card was under the finger all the time")
    #expect(aim.takes(slidUnder, in: Self.frame, at: at(Tokens.Hold.aimSeconds)))
    #expect(!aim.takes(slidUnder, in: Self.frame, at: at(-0.1)), "it landed before the jump")
  }

  @Test("Every step of an animated jump counts, also one that ends where it began")
  func animatedJump() {
    var aim = CardAim()
    for step in 1...10 {
      aim.changed(from: Self.frame.offsetBy(dx: 0, dy: Double(10 - step) * 10), byPerson: false, at: at(Double(step) / 60))
    }
    #expect(!aim.takes(CGPoint(x: 40, y: Self.frame.minY + 4), in: Self.frame, at: at(1)))
  }

  @Test("After a person's own scroll the card waits only until it settled")
  func scroll() {
    var aim = CardAim()
    aim.changed(from: Self.frame.offsetBy(dx: 0, dy: 400), byPerson: true, at: at(0))
    let point = CGPoint(x: 40, y: 240)
    #expect(!aim.takes(point, in: Self.frame, at: at(Tokens.Hold.settleSeconds - 0.1)))
    #expect(aim.takes(point, in: Self.frame, at: at(Tokens.Hold.settleSeconds)))
  }

  @Test("A card that just came or became ready takes no press, neither by a finger nor by a key")
  func appears() {
    var aim = CardAim()
    aim.changed(from: nil, byPerson: false, at: at(0))
    aim.changed(from: nil, byPerson: true, at: at(2))
    for finger in [CGPoint(x: 40, y: 240), nil] {
      #expect(!aim.takes(finger, in: Self.frame, at: at(1)))
      #expect(!aim.takes(finger, in: Self.frame, at: at(2.1)))
      #expect(aim.takes(finger, in: Self.frame, at: at(2 + Tokens.Hold.settleSeconds)))
    }
  }

  @Test("A touch beside the card is not for it; a key has no place")
  func outside() {
    let aim = CardAim()
    #expect(!aim.takes(CGPoint(x: 40, y: Self.frame.maxY + 3), in: Self.frame, at: at(0)))
    #expect(aim.takes(nil, in: Self.frame, at: at(0)))
  }

  @Test("Another card that comes to the very frame of the one before it waits as one that moved there")
  @MainActor
  func sameFrame() async throws {
    let before = HoldPlace()
    before.moved(to: Self.frame)
    before.appeared()
    before.vanished()
    let next = HoldPlace()
    next.moved(to: Self.frame)
    next.appeared()
    #expect(!next.allows())
    #expect(!next.allows(takesRepeat: true), "it came just now")
    try await Task.sleep(for: .seconds(Tokens.Hold.settleSeconds))
    #expect(!next.allows(), "no person brought it")
    #expect(next.allows(takesRepeat: true), "a card that only does what the hold before it asked is ready")
    try await Task.sleep(for: .seconds(Tokens.Hold.aimSeconds - Tokens.Hold.settleSeconds))
    #expect(next.allows())
  }
}
