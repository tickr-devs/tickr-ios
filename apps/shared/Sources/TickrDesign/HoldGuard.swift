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
    /// When the hold ran to its end, or was let go early.
    let ended: Date
    /// Where the finger that held it had landed (`fingerLanded`); nil for a key.
    let point: CGPoint?
    /// When the finger left after it; nil while it is still down.
    var lifted: Date?
    /// When a card in this place was last touched.
    var touched: Date
  }

  /// A finger on the screen.
  private struct Finger {
    /// When and where it had landed, and when it left.
    let landed: Date
    let origin: CGPoint
    var lifted: Date?
    /// Where it was when it last went a step (`Tokens.Hold.scrollStep`) up or down.
    var last: CGPoint
    /// It went further than a hold allows since it landed.
    var dragged = false
  }

  /// The last hold held to its end, or let go early just before its card left; nil once another card
  /// in its place was pressed on purpose.
  private var last: Held?
  /// The last hold let go early, while its card may still stand there.
  private var letGo: Held?
  /// A finger is on the screen (`FingerWatch`).
  private var fingerDown = false
  /// The last landing: when, and where in its window (the Mac: on the screen).
  private var landing: (at: Date, point: CGPoint?)?
  private var fingers: [ObjectIdentifier?: Finger] = [:]
  /// Where the finger on each pressed card had landed; another finger may have landed since.
  private var presses: [UUID: CGPoint] = [:]
  /// When a key was last pressed: a press after it is the key's, not the last finger's.
  private var keyAt: Date?
  /// A finger went further than a hold allows since it landed, and when one that did last went a
  /// step up or down: it scrolls.
  private var dragged = false
  private var draggedAt: Date?
  /// When the last finger left the screen, and when the wheel or the trackpad last scrolled.
  private var liftedAt: Date?
  private var scrolledAt: Date?
  /// The cards' last move, and whether a person moved them (`movedByPerson`).
  private var move: (at: Date, byPerson: Bool)?
  /// The card the finger landed on, and where it stood; nil once the finger is not known there.
  private var pressed: (card: UUID, frame: CGRect, window: ObjectIdentifier?)?

  /// Landings are told by where they are on the screen, the same for all windows (`MouseWatch`), not in
  /// their own window (`FingerWatch`).
  private let sharesScreen: Bool

  nonisolated init(sharesScreen: Bool = HoldGuard.sharesScreen) { self.sharesScreen = sharesScreen }

  #if os(macOS)
  nonisolated static let sharesScreen = true
  #else
  nonisolated static let sharesScreen = false
  #endif

  /// The hold on `card`, standing in `frame` of `window`, ran to its end. The finger is most often
  /// still down.
  func held(_ card: UUID, in frame: CGRect, of window: ObjectIdentifier? = nil, at now: Date) {
    last = Held(card: card, frame: frame, window: window, ended: now, point: presses[card] ?? (fingerDown ? touch?.point : nil),
      lifted: fingerDown ? nil : now, touched: now)
  }

  /// `card` left the screen. Under the finger that counts as held: whoever pressed it lifts and
  /// presses the same place again. So does whoever let its hold go early just before, whether or not a
  /// finger is down again somewhere. The held card that goes by itself (its position is sold) gives its
  /// place to another: the pause there starts anew.
  func vanished(_ card: UUID, at now: Date) {
    let isUnderFinger = fingerDown && pressed?.card == card
    if !isUnderFinger, let letGo, letGo.card == card, !tapped(at: now),
      last.map({ $0.ended < letGo.ended }) != false,
      now.timeIntervalSince(letGo.ended) < Tokens.Hold.repeatSeconds {
      last = letGo
      if fingerDown { last?.lifted = nil }
    }
    if last?.card == card, !tapped(at: now) { last?.touched = now }
    guard fingerDown, let pressed, pressed.card == card, last?.card != card else { return }
    held(card, in: pressed.frame, of: pressed.window, at: now)
  }

  /// A finger landed on `card` in `frame`, or left it: on the place of the last hold it repeats it.
  /// `point`: where that finger had landed; nil takes the last landing.
  func touched(
    _ card: UUID, in frame: CGRect, of window: ObjectIdentifier? = nil, down: Bool, by point: CGPoint? = nil, at now: Date
  ) {
    if down {
      pressed = (card, frame, window)
      presses[card] = point ?? touch?.point
    }
    touchedPlace(frame, of: window, at: now)
  }

  /// Someone touched the place of a card in `frame`, by a finger or a key: on the place of the last hold
  /// the pause starts anew. A key does no more than this: no finger is on its card.
  func touchedPlace(_ frame: CGRect, of window: ObjectIdentifier? = nil, at now: Date) {
    if last?.window == window, last?.frame.intersects(Self.reach(frame)) == true { last?.touched = now }
  }

  /// The hold on `card`, whose finger had landed at `point`, was let go before its end. A finger that
  /// scrolls lets go too, and means no hold.
  func letGo(_ card: UUID, in frame: CGRect, of window: ObjectIdentifier? = nil, by point: CGPoint?, at now: Date) {
    guard !dragged else { return }
    letGo = Held(card: card, frame: frame, window: window, ended: now, point: point, lifted: now, touched: now)
  }

  /// A finger landed at `point`. A lift the system did not tell of was before it, unless another
  /// finger stays down (`beside`).
  func fingerLanded(at now: Date, on point: CGPoint? = nil, finger: ObjectIdentifier? = nil, beside: Bool = false) {
    fingerDown = true
    landing = (now, point)
    if !beside {
      forgetFingers()
      release(at: now)
    }
    fingers[finger] = point.map { Finger(landed: now, origin: $0, last: $0) }
  }

  /// `finger` is at `point` now. A finger that rests still reports small shifts: they scroll nothing.
  func fingerMoved(to point: CGPoint, finger id: ObjectIdentifier? = nil, at now: Date) {
    guard var finger = fingers[id] else { return }
    finger.dragged = finger.dragged || hypot(point.x - finger.origin.x, point.y - finger.origin.y) > Tokens.Hold.slop
    if finger.dragged, abs(point.y - finger.last.y) >= Tokens.Hold.scrollStep {
      finger.last = point
      draggedAt = now
    }
    dragged = dragged || finger.dragged
    if finger.dragged { letGo = nil }
    fingers[id] = finger
  }

  private func forgetFingers() {
    fingers = [:]
    presses = [:]
    dragged = false
    draggedAt = nil
  }

  /// A key was pressed; on `card` it starts a press of its own, which has no place.
  func keyPressed(on card: UUID? = nil, at now: Date) {
    keyAt = now
    if let card { presses[card] = nil }
  }

  /// The last landing, unless a key was pressed after it.
  private var touch: (at: Date, point: CGPoint?)? {
    landing.flatMap { landing in keyAt.map { $0 > landing.at } == true ? nil : landing }
  }

  /// The wheel or the trackpad scrolled.
  func scrolled(at now: Date) { scrolledAt = now }

  /// One finger left while another stays down.
  func fingerLeft(_ id: ObjectIdentifier, at now: Date) { fingers[id]?.lifted = now }

  /// The last finger left the screen.
  func fingerLifted(at now: Date) {
    for id in fingers.keys where fingers[id]?.lifted == nil { fingers[id]?.lifted = now }
    fingerDown = false
    liftedAt = now
    pressed = nil
    presses = [:]
    release(at: now)
  }

  /// The system took the touch away: whether a finger is still down is not known, so no card can
  /// leave under it. A hold whose lift was not told waits for the next landing.
  func fingerCancelled() {
    pressed = nil
    landing = nil
    forgetFingers()
  }

  /// When and where the finger of the press that begins now landed: the newest of those that landed
  /// on the pressed card (`onCard`), else the newest; nil for a key. A quick tap acts after its lift.
  func finger(at now: Date, onCard: (CGPoint) -> Bool = { _ in false }) -> (at: Date, point: CGPoint)? {
    let known = fingers.values.filter { finger in
      (finger.lifted == nil || Self.just(finger.lifted, now)) && keyAt.map { $0 > finger.landed } != true
    }
    let own = known.filter { onCard($0.origin) }
    return (own.isEmpty ? known : own).max { $0.landed < $1.landed }.map { ($0.landed, $0.origin) }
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
  /// `insisting`: whether that limit lets the press through; without it only the pause does.
  func allows(
    _ card: UUID, in frame: CGRect, of window: ObjectIdentifier? = nil, placed: Date, since: Date,
    insisting: Bool = true, at now: Date
  ) -> Bool {
    guard let last, last.card != card, last.window == window,
      last.frame.intersects(placed > last.ended ? Self.reach(frame) : frame)
    else { return true }
    guard let lifted = last.lifted else { return false }
    guard now.timeIntervalSince(last.touched) >= Tokens.Hold.repeatSeconds
      || insisting && now.timeIntervalSince(max(lifted, since)) >= Tokens.Hold.repeatLimitSeconds
    else { return false }
    self.last = nil
    return true
  }

  /// Whether a press on `card`, an answer in `window`, repeats another card's hold. A sheet measures its
  /// frames from its own corner, so an answer there is judged by where the two presses landed, on the Mac
  /// (where it is a window too) on the screen, elsewhere in the window that holds the page and the sheet:
  /// it repeats the hold when it landed within `Tokens.Hold.samePlace` of where the hold had landed. A key
  /// has no place and counts as a repeat. Such a press is meant only after `Tokens.Hold.repeatSeconds`
  /// without another try, and at the latest `Tokens.Hold.repeatLimitSeconds` after the lift: whoever
  /// keeps choosing it gets through (`insisting`). A lift nobody told of (`fingerCancelled`) counts from
  /// the hold's end.
  func repeatsHold(on card: UUID? = nil, over window: ObjectIdentifier?, insisting: Bool = true, at now: Date) -> Bool {
    guard let last, last.card != card, sharesScreen || last.window == window else { return false }
    let answer = touch.flatMap { $0.at > last.ended ? $0 : nil }
    if let answer {
      guard let from = last.point, let to = answer.point,
        hypot(to.x - from.x, to.y - from.y) <= Tokens.Hold.samePlace else { return false }
    }
    let lifted = last.lifted ?? last.ended
    let pressed = answer?.at ?? now
    guard pressed.timeIntervalSince(max(last.touched, lifted)) < Tokens.Hold.repeatSeconds,
      !insisting || pressed.timeIntervalSince(lifted) < Tokens.Hold.repeatLimitSeconds
    else { return false }
    self.last?.touched = now
    return true
  }

  /// Whether `press` (`finger(at:)`) landed after the last hold in `window`, and further from where that
  /// hold had landed than a finger that repeats it (`Tokens.Hold.samePlace`). A key has no place.
  func landedAwayFromHold(_ press: (at: Date, point: CGPoint)?, of window: ObjectIdentifier? = nil) -> Bool {
    guard let last, sharesScreen || last.window == window, let from = last.point, let press, press.at > last.ended
    else { return false }
    return hypot(press.point.x - from.x, press.point.y - from.y) > Tokens.Hold.samePlace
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
  /// press may repeat that hold; it only has to land on the card once it stood there a moment. A
  /// press where that hold had landed may repeat it, and so may a key, which has no place; a short tap
  /// (`Tokens.Hold.shortTapSeconds`) on an answer that takes one does not. Such an answer always has the
  /// short tap as its way through, so a finger that keeps holding there never gives it. Neither does it
  /// start the bot where Stop was held (`AfterHold.waitsForAPause`): that takes a pause.
  func allows(_ afterHold: ActionCard.AfterHold = .waits, at now: Date = .now) -> Bool {
    let finger = finger(at: now)
    let pressed = finger?.at ?? now
    let point = finger.flatMap { inPage($0.point) }
    let isShortTap = finger != nil && now.timeIntervalSince(pressed) < Tokens.Hold.shortTapSeconds
    let answers = afterHold == .waitsAtTheFinger || afterHold == .takesShortTap
    let isAnswer = afterHold == .takesShortTap && isShortTap
      || answers && holds.landedAwayFromHold(finger, of: window)
    let insisting = afterHold != .waitsForAPause && (afterHold != .takesShortTap || finger == nil)
    // Asked for an answer too: when its press goes down, the pause before it can still be told. The
    // press then counts as a touch of the place itself, and its end, asked again, may be a long press.
    let isMeant = aim.takes(point, in: frame, at: pressed)
      && holds.allows(card, in: frame, of: window, placed: placed, since: since, insisting: insisting, at: pressed)
    let repeats = answers && holds.repeatsHold(on: card, over: window, insisting: insisting, at: now)
    if isAnswer {
      return point.map(frame.contains) != false && pressed.timeIntervalSince(since) >= Tokens.Hold.settleSeconds
    }
    return isMeant && !repeats
  }

  /// Whether the press that ends now on this card was longer than a tap. A key has no length.
  func isLongPress(at now: Date) -> Bool {
    finger(at: now).map { now.timeIntervalSince($0.at) >= Tokens.Hold.shortTapSeconds } ?? false
  }

  /// The finger of the press that begins now on this card.
  private func finger(at now: Date) -> (at: Date, point: CGPoint)? {
    holds.finger(at: now) { inPage($0).map(frame.contains) == true }
  }

  /// `point` of the window where `frame` is measured; nil when the card is in none.
  private func inPage(_ point: CGPoint) -> CGPoint? {
    local?(point).map { CGPoint(x: frame.minX + $0.x, y: frame.minY + $0.y) }
  }

  /// A finger landed on the card or left it. `holding`: the card is held, not tapped, so a finger that
  /// leaves after longer than a tap let its hold go (after its end, `held`, that is the same hold).
  func touched(down: Bool, holding: Bool = false, at now: Date = .now) {
    if holding, !down, isLongPress(at: now) { holds.letGo(card, in: frame, of: window, by: finger(at: now)?.point, at: now) }
    holds.touched(card, in: frame, of: window, down: down, by: down ? finger(at: now)?.point : nil, at: now)
  }
  func vanished(at now: Date = .now) { holds.vanished(card, at: now) }
  func held(at now: Date = .now) { holds.held(card, in: frame, of: window, at: now) }
  func keyed(at now: Date = .now) { holds.keyPressed(on: card, at: now) }
  /// A key went down on the card or left it (`HoldGuard.touchedPlace`).
  func keyTouched(at now: Date = .now) { holds.touchedPlace(frame, of: window, at: now) }
}
