import SwiftUI
import TickrKit

/// Which holds a card must not take: those meant for another card. A finger that repeats a hold
/// presses the place, not the card, so a card that comes to stand there would act for it.
struct HoldGuard {
  private struct Held {
    let card: UUID
    let frame: CGRect
    var at: Date
  }

  /// The last hold held to its end, and when a card in its place was last touched.
  private var last: Held?

  /// The hold on `card`, standing in `frame`, ran to its end.
  mutating func held(_ card: UUID, in frame: CGRect, at now: Date) {
    last = Held(card: card, frame: frame, at: now)
  }

  /// A finger landed on a card in `frame`, or left it: on the place of the last hold it repeats it.
  mutating func touched(_ frame: CGRect, at now: Date) {
    if last?.frame.intersects(frame) == true { last?.at = now }
  }

  /// Whether a hold that begins now on `card` is meant for it. Not when the card came to `frame`
  /// (or became ready) within `Tokens.Hold.settleSeconds`, nor when it stands where another card
  /// was held and `Tokens.Hold.repeatSeconds` without a touch there have not passed.
  func allows(_ card: UUID, in frame: CGRect, since: Date, at now: Date) -> Bool {
    guard now.timeIntervalSince(since) >= Tokens.Hold.settleSeconds else { return false }
    guard let last, last.card != card, last.frame.intersects(frame) else { return true }
    return now.timeIntervalSince(last.at) >= Tokens.Hold.repeatSeconds
  }
}

/// The one guard of all hold cards (`Container.holdGuards`).
@MainActor
final class HoldGuards {
  var current = HoldGuard()

  nonisolated init() {}
}

extension Container {
  /// What the hold cards know of each other's holds (`HoldGuard`).
  @MainActor
  var holdGuards: Factory<HoldGuards> {
    self { HoldGuards() }.cached
  }
}

/// Where a hold card stands and since when it can be held there. A reference, not view state:
/// scrolling moves the card all the time and must not draw it again.
@MainActor
final class HoldPlace {
  let card = UUID()
  private(set) var frame = CGRect.zero
  private(set) var since = Date.now
  private let guards = Container.shared.holdGuards()

  func moved(to new: CGRect) {
    guard new != frame else { return }
    frame = new
    settle()
  }

  /// The card appeared, moved or became ready just now.
  func settle() { since = .now }

  func allows() -> Bool { guards.current.allows(card, in: frame, since: since, at: .now) }
  func touched() { guards.current.touched(frame, at: .now) }
  func held() { guards.current.held(card, in: frame, at: .now) }
}
