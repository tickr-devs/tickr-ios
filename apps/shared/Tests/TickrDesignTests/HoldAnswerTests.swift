import CoreGraphics
import FactoryTesting
import Foundation
import Testing
@testable import TickrDesign
import TickrKit

/// Long presses on an answer that stands where the hold before it had landed.
@MainActor
@Suite(.container) struct HoldAnswerTests {
  static let start = Date(timeIntervalSince1970: 1_700_000_000)
  static let frame = CGRect(x: 0, y: 200, width: 300, height: 90)
  static let finger = CGPoint(x: 40, y: 245)
  /// When the hold ended, its finger left and the answer came.
  static let asked = 10.0
  static let limit = Tokens.Hold.repeatLimitSeconds

  /// Where the answer stands: in place of the held card, in a sheet of the same window with frames of
  /// its own (iPad), or in a sheet that is a window of its own (Mac).
  enum Ground: CaseIterable, Sendable { case page, sheet, window }

  private var holds: HoldGuard { Container.shared.holdGuard() }

  private func at(_ seconds: Double) -> Date { Self.start.addingTimeInterval(Self.asked + seconds) }

  /// The answer on `ground`, over the point where a finger just held another card.
  private func answer(on ground: Ground) -> HoldPlace {
    if ground == .window { Container.shared.holdGuard.register { HoldGuard(sharesScreen: true) } }
    let held = card(in: Self.frame, since: -Self.asked)
    holds.fingerLanded(at: at(-1), on: Self.finger)
    held.held(at: at(0))
    holds.fingerLifted(at: at(0))
    let answer = card(in: ground == .page ? Self.frame : Self.frame.offsetBy(dx: 0, dy: 2 * Self.frame.height), since: 0)
    if ground == .window { answer.window = ObjectIdentifier(answer) }
    return answer
  }

  private func card(in frame: CGRect, since seconds: Double) -> HoldPlace {
    let place = HoldPlace()
    place.local = { CGPoint(x: $0.x - Self.frame.minX, y: $0.y - Self.frame.minY) }
    place.moved(to: frame, at: at(seconds))
    place.appeared(at: at(seconds))
    return place
  }

  /// Whether `answer` takes a long press that lands at `seconds`: asked when the finger lands, before
  /// that counts as a touch, and at its end.
  private func takes(_ answer: HoldPlace, _ afterHold: ActionCard.AfterHold, at seconds: Double) -> Bool {
    let (press, end) = (at(seconds), at(seconds + Tokens.Hold.shortTapSeconds))
    holds.fingerLanded(at: press, on: Self.finger)
    let begins = answer.allows(afterHold, at: press)
    answer.touched(down: true, at: press)
    let ends = answer.allows(afterHold, at: end)
    holds.fingerLifted(at: end)
    answer.touched(down: false, at: end)
    return begins && ends
  }

  @Test("It is taken once the finger paused", arguments: Ground.allCases,
    [ActionCard.AfterHold.takesShortTap, .waitsAtTheFinger])
  func pause(ground: Ground, afterHold: ActionCard.AfterHold) {
    #expect(takes(answer(on: ground), afterHold, at: Tokens.Hold.repeatSeconds))
  }

  @Test("A held answer lets one who keeps pressing through at the limit", arguments: Ground.allCases)
  func insisting(ground: Ground) {
    let answer = answer(on: ground)
    for seconds in stride(from: 1, to: Self.limit, by: 1) { #expect(!takes(answer, .waitsAtTheFinger, at: seconds)) }
    #expect(takes(answer, .waitsAtTheFinger, at: Self.limit))
  }

  @Test("An answer that takes a tap is never given by one who keeps holding, only after the pause", arguments: Ground.allCases)
  func holdingOn(ground: Ground) {
    let answer = answer(on: ground)
    let last = 3 * Self.limit
    for seconds in stride(from: 1, through: last, by: 1) { #expect(!takes(answer, .takesShortTap, at: seconds)) }
    #expect(takes(answer, .takesShortTap, at: last + Tokens.Hold.shortTapSeconds + Tokens.Hold.repeatSeconds))
  }
}
