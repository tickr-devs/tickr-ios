import SwiftUI
import TickrKit

/// Which presses a card must not take: those meant for another card. A finger that repeats a hold
/// presses the place, not the card, so a card that comes to stand there would act for it.
@MainActor
final class HoldGuard {
  private struct Held {
    let card: UUID
    let frame: CGRect
    let ended: Date
    /// When a card in this place was last touched.
    var touched: Date
  }

  /// The last hold held to its end; nil once another card in its place was pressed on purpose.
  private var last: Held?

  nonisolated init() {}

  /// The hold on `card`, standing in `frame`, ran to its end.
  func held(_ card: UUID, in frame: CGRect, at now: Date) {
    last = Held(card: card, frame: frame, ended: now, touched: now)
  }

  /// A finger landed on a card in `frame`, or left it: on the place of the last hold it repeats it.
  func touched(_ frame: CGRect, at now: Date) {
    if last?.frame.intersects(Self.reach(frame)) == true { last?.touched = now }
  }

  /// Whether a press that begins now on `card` is meant for it. Not when the card came to `frame`
  /// at `placed`, or became ready there at `since`, less than `Tokens.Hold.settleSeconds` ago.
  /// Where another card was held, only once nobody touched the place for
  /// `Tokens.Hold.repeatSeconds`, and at the latest `Tokens.Hold.repeatLimitSeconds` after the
  /// card stood there ready: someone who keeps pressing it must get through. A card that came
  /// after that hold stands in its place already when a touch there reaches it.
  func allows(_ card: UUID, in frame: CGRect, placed: Date, since: Date, at now: Date) -> Bool {
    guard now.timeIntervalSince(since) >= Tokens.Hold.settleSeconds else { return false }
    guard let last, last.card != card,
      last.frame.intersects(placed > last.ended ? Self.reach(frame) : frame)
    else { return true }
    guard now.timeIntervalSince(last.touched) >= Tokens.Hold.repeatSeconds
      || now.timeIntervalSince(max(last.ended, since)) >= Tokens.Hold.repeatLimitSeconds
    else { return false }
    self.last = nil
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
  var holdGuard: Factory<HoldGuard> {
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

  func allows() -> Bool { holds.allows(card, in: frame, placed: placed, since: since, at: .now) }
  func touched() { holds.touched(frame, at: .now) }
  func held() { holds.held(card, in: frame, at: .now) }
}
