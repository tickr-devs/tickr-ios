import SwiftUI
import TickrKit

/// Which presses a card must not take: those meant for another card. A finger that repeats a hold
/// presses the place, not the card, so a card that comes to stand there would act for it.
@MainActor
public final class HoldGuard {
  private struct Held {
    let card: UUID
    let frame: CGRect
    /// The card's window: frames of two windows have nothing to do with each other.
    let window: ObjectIdentifier?
    /// When the hold ran to its end.
    let ended: Date
    /// Where the finger that held it had landed (`fingerLanded`); nil for a key.
    let point: CGPoint?
    /// When the finger left after it; nil while it is still down.
    var lifted: Date?
    /// When a card in this place was last touched.
    var touched: Date
  }

  /// The last hold held to its end; nil once another card in its place was pressed on purpose.
  private var last: Held?
  /// A finger is on the screen (`FingerWatch`).
  private var fingerDown = false
  /// The last landing: when, and where in its window (the Mac: on the screen).
  private var landing: (at: Date, point: CGPoint?)?
  /// The card the finger landed on, and where it stood; nil once the finger is not known there.
  private var pressed: (card: UUID, frame: CGRect, window: ObjectIdentifier?)?

  nonisolated init() {}

  /// The hold on `card`, standing in `frame` of `window`, ran to its end. The finger is most often
  /// still down.
  func held(_ card: UUID, in frame: CGRect, of window: ObjectIdentifier? = nil, at now: Date) {
    last = Held(card: card, frame: frame, window: window, ended: now, point: fingerDown ? landing?.point : nil,
      lifted: fingerDown ? nil : now, touched: now)
  }

  /// `card` left the screen. Under the finger that counts as held: whoever pressed it lifts and
  /// presses the same place again.
  func vanished(_ card: UUID, at now: Date) {
    guard fingerDown, let pressed, pressed.card == card, last?.card != card else { return }
    held(card, in: pressed.frame, of: pressed.window, at: now)
  }

  /// A finger landed on `card` in `frame`, or left it: on the place of the last hold it repeats it.
  func touched(_ card: UUID, in frame: CGRect, of window: ObjectIdentifier? = nil, down: Bool, at now: Date) {
    if down { pressed = (card, frame, window) }
    if last?.window == window, last?.frame.intersects(Self.reach(frame)) == true { last?.touched = now }
  }

  /// A finger came to a screen without one, at `point`. A lift the system did not tell of was
  /// before it.
  func fingerLanded(at now: Date, on point: CGPoint? = nil) {
    fingerDown = true
    landing = (now, point)
    release(at: now)
  }

  /// The last finger left the screen.
  func fingerLifted(at now: Date) {
    fingerDown = false
    pressed = nil
    release(at: now)
  }

  /// The system took the touch away: whether a finger is still down is not known, so no card can
  /// leave under it. A hold whose lift was not told waits for the next landing.
  func fingerCancelled() { pressed = nil }

  /// The finger of the last hold is up: the wait of the other cards starts here.
  private func release(at now: Date) {
    guard last != nil, last?.lifted == nil else { return }
    last?.lifted = now
    last?.touched = now
  }

  /// Whether a press that begins now on `card` is meant for it. Not when the card came to `frame`
  /// at `placed`, or became ready there at `since`, less than `Tokens.Hold.settleSeconds` ago.
  /// Where another card of the same window was held, only once that finger left and nobody touched the place for
  /// `Tokens.Hold.repeatSeconds`, and at the latest `Tokens.Hold.repeatLimitSeconds` after the
  /// finger left and the card stood there ready: someone who keeps pressing it must get through. A
  /// card that came after that hold stands in its place already when a touch there reaches it.
  func allows(
    _ card: UUID, in frame: CGRect, of window: ObjectIdentifier? = nil, placed: Date, since: Date, at now: Date
  ) -> Bool {
    guard now.timeIntervalSince(since) >= Tokens.Hold.settleSeconds else { return false }
    guard let last, last.card != card, last.window == window,
      last.frame.intersects(placed > last.ended ? Self.reach(frame) : frame)
    else { return true }
    guard let lifted = last.lifted else { return false }
    guard now.timeIntervalSince(last.touched) >= Tokens.Hold.repeatSeconds
      || now.timeIntervalSince(max(lifted, since)) >= Tokens.Hold.repeatLimitSeconds
    else { return false }
    self.last = nil
    return true
  }

  /// Whether the answer just given to a system alert repeats the last hold: the alert opened over
  /// the held card, and the finger that repeats the hold hit its button. It does when it landed
  /// within `Tokens.Hold.samePlace` of where the hold had landed: the button beside it is as near as
  /// the card is large, and a quick answer there is meant. An answer by a key has no place and
  /// counts as a repeat. Such an answer is meant only after `Tokens.Hold.repeatSeconds` without
  /// another try, and at the latest `Tokens.Hold.repeatLimitSeconds` after the lift: whoever keeps
  /// choosing it gets through. A lift nobody told of (`fingerCancelled`) counts from the hold's end.
  public func repeatsHold(at now: Date) -> Bool {
    guard let last else { return false }
    let answer = landing.flatMap { $0.at > last.ended ? $0 : nil }
    if let answer {
      guard let from = last.point, let to = answer.point,
        hypot(to.x - from.x, to.y - from.y) <= Tokens.Hold.samePlace else { return false }
    }
    let lifted = last.lifted ?? last.ended
    let pressed = answer?.at ?? now
    guard pressed.timeIntervalSince(max(last.touched, lifted)) < Tokens.Hold.repeatSeconds,
      pressed.timeIntervalSince(lifted) < Tokens.Hold.repeatLimitSeconds
    else { return false }
    self.last?.touched = now
    return true
  }

  /// Where a touch can land and still go to a card in `frame`.
  private static func reach(_ frame: CGRect) -> CGRect {
    frame.insetBy(dx: -Tokens.Hold.touchReach, dy: -Tokens.Hold.touchReach)
  }
}

extension Container {
  /// The one guard of all action cards: what they know of each other's holds.
  @MainActor
  public var holdGuard: Factory<HoldGuard> {
    self { HoldGuard() }.cached
  }
}

/// Where a card stands and since when it can be pressed there. A reference, not view state:
/// scrolling moves the card all the time and must not draw it again.
@MainActor
final class HoldPlace {
  let card = UUID()
  private(set) var frame = CGRect.zero
  private(set) var placed = Date.now
  private(set) var since = Date.now
  /// The window the card stands in (`watchesFingers`).
  var window: ObjectIdentifier?
  private let holds = Container.shared.holdGuard()

  func moved(to new: CGRect) {
    guard new != frame else { return }
    frame = new
    appeared()
  }

  /// The card came to where it stands just now.
  func appeared() {
    placed = .now
    settle()
  }

  /// The card became ready just now.
  func settle() { since = .now }

  func allows() -> Bool { holds.allows(card, in: frame, of: window, placed: placed, since: since, at: .now) }
  func touched(down: Bool) { holds.touched(card, in: frame, of: window, down: down, at: .now) }
  func vanished() { holds.vanished(card, at: .now) }
  func held() { holds.held(card, in: frame, of: window, at: .now) }
}
