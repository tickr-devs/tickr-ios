import CoreGraphics
import FactoryTesting
import Foundation
import Testing
@testable import TickrDesign
import TickrKit

/// Stop turns into Start under a person who keeps letting Stop's hold go too early.
@MainActor
@Suite(.container) struct HoldLetGoTests {
  static let start = Date(timeIntervalSince1970: 1_700_000_000)
  static let frame = CGRect(x: 0, y: 200, width: 300, height: 90)
  static let finger = CGPoint(x: 40, y: 245)
  /// When a press comes, long after the card did, and how long it lasts: longer than a tap.
  static let pressed = 10.0
  nonisolated static let long = Tokens.Hold.shortTapSeconds + 0.1
  static let lifted = pressed + long
  /// When the card gives its place to the next one.
  static let gone = lifted + 1

  private let stop: HoldPlace
  private var holds: HoldGuard { Container.shared.holdGuard() }

  init() {
    stop = HoldPlace()
    Self.stand(stop, since: 0)
  }

  private static func at(_ seconds: Double) -> Date { start.addingTimeInterval(seconds) }

  private static func stand(_ place: HoldPlace, in frame: CGRect = frame, since seconds: Double) {
    place.local = { CGPoint(x: $0.x - frame.minX, y: $0.y - frame.minY) }
    place.moved(to: frame, at: at(seconds))
    place.appeared(at: at(seconds))
  }

  /// A finger on Stop from `pressed`, let go after `seconds`.
  private func press(for seconds: Double = Self.long, holding: Bool = true, dragging: Bool = false) {
    holds.fingerLanded(at: Self.at(Self.pressed), on: Self.finger)
    stop.touched(down: true, holding: holding, at: Self.at(Self.pressed))
    if dragging {
      holds.fingerMoved(to: CGPoint(x: Self.finger.x, y: Self.finger.y + Tokens.Hold.slop + 1), at: Self.at(Self.pressed))
    }
    stop.touched(down: false, holding: holding, at: Self.at(Self.pressed + seconds))
    holds.fingerLifted(at: Self.at(Self.pressed + seconds))
  }

  /// Stop leaves at `gone`; whether Start, in its place, takes a press `seconds` later.
  private func startTakes(_ seconds: Double, after gone: Double = Self.gone) -> Bool {
    let start = HoldPlace()
    Self.stand(start, since: gone)
    let press = Self.at(gone + seconds)
    holds.fingerLanded(at: press, on: Self.finger)
    return start.allows(at: press)
  }

  @Test("A hold let go early makes the card that takes the place wait until the finger paused")
  func waits() {
    press()
    stop.vanished(at: Self.at(Self.gone))
    #expect(!startTakes(Tokens.Hold.repeatSeconds - 0.1))
    #expect(startTakes(Tokens.Hold.repeatSeconds))
  }

  @Test("A short tap, a slow tap on a card that is tapped, and a scroll are no hold let go", arguments: [
    (Tokens.Hold.shortTapSeconds - 0.1, true, false), (Self.long, false, false), (Self.long, true, true),
  ])
  func noHold(seconds: Double, holding: Bool, dragging: Bool) {
    press(for: seconds, holding: holding, dragging: dragging)
    stop.vanished(at: Self.at(Self.gone))
    #expect(startTakes(Tokens.Hold.aimSeconds))
  }

  @Test("The length counts from the finger's landing, not from when the card learned of it")
  func landing() {
    holds.fingerLanded(at: Self.at(Self.pressed), on: Self.finger)
    stop.touched(down: true, holding: true, at: Self.at(Self.pressed + 0.2))
    stop.touched(down: false, holding: true, at: Self.at(Self.lifted))
    holds.fingerLifted(at: Self.at(Self.lifted))
    stop.vanished(at: Self.at(Self.gone))
    #expect(!startTakes(Tokens.Hold.aimSeconds))
  }

  @Test("The finger is down again and the card was not told: the next one waits from the lift")
  func downAgain() {
    press()
    holds.fingerLanded(at: Self.at(Self.gone - 0.1), on: Self.finger)
    stop.vanished(at: Self.at(Self.gone))
    let lift = 3.0
    holds.fingerLifted(at: Self.at(Self.gone + lift))
    #expect(!startTakes(lift + Tokens.Hold.repeatSeconds - 0.1))
    #expect(startTakes(lift + Tokens.Hold.repeatSeconds))
  }

  @Test("A card that a tap takes away gives its place without a wait")
  func leavesOnPurpose() {
    press()
    holds.fingerLanded(at: Self.at(Self.gone - 0.2), on: CGPoint(x: Self.finger.x, y: 0))
    holds.fingerLifted(at: Self.at(Self.gone - 0.1))
    stop.vanished(at: Self.at(Self.gone))
    #expect(startTakes(Tokens.Hold.aimSeconds))
  }

  @Test("A finger that scrolls after a hold let go repeats nothing")
  func scrollAfterwards() {
    press()
    holds.fingerLanded(at: Self.at(Self.gone - 0.4), on: Self.finger)
    holds.fingerMoved(to: CGPoint(x: Self.finger.x, y: Self.finger.y + Tokens.Hold.slop + 1), at: Self.at(Self.gone - 0.3))
    holds.fingerLifted(at: Self.at(Self.gone - 0.1))
    stop.vanished(at: Self.at(Self.gone))
    #expect(startTakes(Tokens.Hold.aimSeconds))
  }

  @Test("A hold let go long before the card left no longer counts")
  func longAgo() {
    press()
    let gone = Self.lifted + Tokens.Hold.repeatSeconds
    stop.vanished(at: Self.at(gone))
    #expect(startTakes(Tokens.Hold.aimSeconds, after: gone))
  }

  @Test("A hold let go early does not replace a newer hold on another card")
  func newerHold() {
    press()
    let below = HoldPlace()
    let place = Self.frame.offsetBy(dx: 0, dy: 2 * Self.frame.height)
    Self.stand(below, in: place, since: 0)
    below.held(at: Self.at(Self.gone - 0.1))
    stop.vanished(at: Self.at(Self.gone))
    let next = HoldPlace()
    Self.stand(next, in: place, since: Self.gone)
    let press = Self.at(Self.gone + Tokens.Hold.aimSeconds)
    holds.fingerLanded(at: press, on: CGPoint(x: Self.finger.x, y: place.midY))
    #expect(!next.allows(at: press))
  }
}
