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
  /// Where each finger on the screen had landed.
  private var origins: [ObjectIdentifier?: CGPoint] = [:]
  /// When a key was last pressed: a press after it is the key's, not the last finger's.
  private var keyAt: Date?
  /// A finger went further than a hold allows since it landed, and when it last moved up or down
  /// after that: it scrolls.
  private var dragged = false
  private var draggedAt: Date?
  /// When the last finger left the screen, and when the wheel or the trackpad last scrolled.
  private var liftedAt: Date?
  private var scrolledAt: Date?
  /// The cards' last move, and whether a person moved them (`movedByPerson`).
  private var move: (at: Date, byPerson: Bool)?
  /// The card the finger landed on, and where it stood; nil once the finger is not known there.
  private var pressed: (card: UUID, frame: CGRect, window: ObjectIdentifier?)?

  nonisolated init() {}

  /// The hold on `card`, standing in `frame` of `window`, ran to its end. The finger is most often
  /// still down.
  func held(_ card: UUID, in frame: CGRect, of window: ObjectIdentifier? = nil, at now: Date) {
    last = Held(card: card, frame: frame, window: window, ended: now, point: fingerDown ? touch?.point : nil,
      lifted: fingerDown ? nil : now, touched: now)
  }

  /// `card` left the screen. Under the finger that counts as held: whoever pressed it lifts and
  /// presses the same place again. The held card that goes by itself (its position is sold) gives
  /// its place to another: the pause there starts anew.
  func vanished(_ card: UUID, at now: Date) {
    if last?.card == card, !tapped(at: now) { last?.touched = now }
    guard fingerDown, let pressed, pressed.card == card, last?.card != card else { return }
    held(card, in: pressed.frame, of: pressed.window, at: now)
  }

  /// A finger landed on `card` in `frame`, or left it: on the place of the last hold it repeats it.
  func touched(_ card: UUID, in frame: CGRect, of window: ObjectIdentifier? = nil, down: Bool, at now: Date) {
    if down { pressed = (card, frame, window) }
    if last?.window == window, last?.frame.intersects(Self.reach(frame)) == true { last?.touched = now }
  }

  /// A finger landed at `point`. A lift the system did not tell of was before it, unless another
  /// finger stays down (`beside`).
  func fingerLanded(at now: Date, on point: CGPoint? = nil, finger: ObjectIdentifier? = nil, beside: Bool = false) {
    fingerDown = true
    landing = (now, point)
    if !beside {
      origins = [:]
      stopDrag()
      release(at: now)
    }
    origins[finger] = point
  }

  /// `finger` is at `point` now.
  func fingerMoved(to point: CGPoint, finger: ObjectIdentifier? = nil, at now: Date) {
    guard let from = origins[finger], hypot(point.x - from.x, point.y - from.y) > Tokens.Hold.slop else { return }
    dragged = true
    // The pages scroll up and down: a finger drawn along a chart moves none.
    if abs(point.y - from.y) >= abs(point.x - from.x) { draggedAt = now }
  }

  private func stopDrag() {
    dragged = false
    draggedAt = nil
  }

  /// A key was pressed.
  func keyPressed(at now: Date) { keyAt = now }

  /// The last landing, unless a key was pressed after it.
  private var touch: (at: Date, point: CGPoint?)? {
    landing.flatMap { landing in keyAt.map { $0 > landing.at } == true ? nil : landing }
  }

  /// The wheel or the trackpad scrolled.
  func scrolled(at now: Date) { scrolledAt = now }

  /// The last finger left the screen.
  func fingerLifted(at now: Date) {
    fingerDown = false
    liftedAt = now
    pressed = nil
    release(at: now)
  }

  /// The system took the touch away: whether a finger is still down is not known, so no card can
  /// leave under it. A hold whose lift was not told waits for the next landing.
  func fingerCancelled() {
    pressed = nil
    landing = nil
    origins = [:]
    stopDrag()
  }

  /// When and where the finger of the press that begins now landed; nil for a key. A quick tap acts
  /// after its lift.
  func finger(at now: Date) -> (at: Date, point: CGPoint)? {
    guard fingerDown || Self.just(liftedAt, now), let touch, let point = touch.point else { return nil }
    return (touch.at, point)
  }

  /// Whether the cards that move now do so by a person's hand: a scroll, also while it glides on
  /// after the lift, or a tap. Otherwise the page moved by itself, also under a finger that rests
  /// on it or just after a scroll ended.
  func movedByPerson(at now: Date) -> Bool {
    let glidesOn = move?.byPerson == true && Self.glides(move?.at, now)
    let lifts = draggedAt != nil && !fingerDown && Self.glides(liftedAt, now)
    let scrolls = Self.glides(draggedAt, now) || lifts || Self.glides(scrolledAt, now) || glidesOn
    let own = scrolls || tapped(at: now)
    move = (now, own)
    return own
  }

  /// Whether a card that comes or goes now does so by a person's tap (a tab, a sheet, another
  /// position's chip). A scroll brings no other card to a place.
  func tapped(at now: Date) -> Bool {
    guard !fingerDown, !dragged, Self.just(liftedAt, now), let liftedAt else { return false }
    return Self.just(landing?.at, liftedAt)
  }

  /// Whether a scroll that moved the page at `then` can still move it at `now`.
  private static func glides(_ then: Date?, _ now: Date) -> Bool {
    then.map { now.timeIntervalSince($0) < Tokens.Hold.glideSeconds } ?? false
  }

  /// Whether `then` was less than `Tokens.Hold.settleSeconds` before `now`.
  private static func just(_ then: Date?, _ now: Date) -> Bool {
    then.map { now.timeIntervalSince($0) < Tokens.Hold.settleSeconds } ?? false
  }

  /// The finger of the last hold is up: the wait of the other cards starts here.
  private func release(at now: Date) {
    guard last != nil, last?.lifted == nil else { return }
    last?.lifted = now
    last?.touched = now
  }

  /// Whether a press that begins now on `card` repeats no other card's hold. The card came to
  /// `frame` at `placed` and stands there ready since `since`.
  /// Where another card of the same window was held, only once that finger left and nobody touched the place for
  /// `Tokens.Hold.repeatSeconds`, and at the latest `Tokens.Hold.repeatLimitSeconds` after the
  /// finger left and the card stood there ready: someone who keeps pressing it must get through. A
  /// card that came after that hold stands in its place already when a touch there reaches it.
  func allows(
    _ card: UUID, in frame: CGRect, of window: ObjectIdentifier? = nil, placed: Date, since: Date, at now: Date
  ) -> Bool {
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
    let answer = touch.flatMap { $0.at > last.ended ? $0 : nil }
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

  /// Whether the last finger landed after the last hold in `window`, and further from where that hold
  /// had landed than a finger that repeats it (`Tokens.Hold.samePlace`). A key has no place.
  func landedAwayFromHold(of window: ObjectIdentifier? = nil) -> Bool {
    guard let last, last.window == window, let from = last.point,
      let touch, touch.at > last.ended, let to = touch.point else { return false }
    return hypot(to.x - from.x, to.y - from.y) > Tokens.Hold.samePlace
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
  /// The window the card stands in, and where in the card a point of that window (the Mac: of the
  /// screen) is (`watchesFingers`).
  var window: ObjectIdentifier?
  var local: ((CGPoint) -> CGPoint?)?
  private var aim = CardAim()
  private let holds = Container.shared.holdGuard()

  func moved(to new: CGRect, at now: Date = .now) {
    guard new != frame else { return }
    let moved = holds.movedByPerson(at: now)
    // Its first frame: the card comes, it does not move.
    let came = frame == .zero
    self.came(from: came ? nil : frame, byPerson: came ? holds.tapped(at: now) : moved, at: now)
    frame = new
  }

  /// The card came to the screen just now.
  func appeared(at now: Date = .now) {
    came(from: nil, byPerson: holds.tapped(at: now), at: now)
  }

  /// The card came to where it stands just now.
  private func came(from: CGRect?, byPerson: Bool, at now: Date) {
    placed = now
    since = now
    aim.changed(from: from, byPerson: byPerson, at: now)
  }

  /// The card became ready just now.
  func settle(at now: Date = .now) {
    since = now
    aim.changed(from: nil, byPerson: true, at: now)
  }

  /// Whether a press that begins now is meant for this card: the finger aimed at it (`CardAim`),
  /// and it repeats no hold of another (`HoldGuard.allows`). Judged by the moment the finger
  /// landed: inside a scrolling page the card learns of it a little later.
  /// An answer to the hold before it (`ActionCard.AfterHold`) has nothing to wait for unless the
  /// finger may repeat that hold; it only has to land on the card once it stood there a moment.
  func allows(_ afterHold: ActionCard.AfterHold = .waits, at now: Date = .now) -> Bool {
    let finger = holds.finger(at: now)
    let pressed = finger?.at ?? now
    let point = finger.flatMap { local?($0.point) }.map { CGPoint(x: frame.minX + $0.x, y: frame.minY + $0.y) }
    if afterHold == .welcomes || afterHold == .waitsAtTheFinger && holds.landedAwayFromHold(of: window) {
      return point.map(frame.contains) != false && pressed.timeIntervalSince(since) >= Tokens.Hold.settleSeconds
    }
    return aim.takes(point, in: frame, at: pressed)
      && holds.allows(card, in: frame, of: window, placed: placed, since: since, at: pressed)
  }
  func touched(down: Bool, at now: Date = .now) { holds.touched(card, in: frame, of: window, down: down, at: now) }
  func vanished(at now: Date = .now) { holds.vanished(card, at: now) }
  func held(at now: Date = .now) { holds.held(card, in: frame, of: window, at: now) }
  func keyed(at now: Date = .now) { holds.keyPressed(at: now) }
}
