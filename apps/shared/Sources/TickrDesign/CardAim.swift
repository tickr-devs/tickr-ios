import CoreGraphics
import Foundation

/// What a card can know of a finger's aim. A press is meant for what stood under the finger while
/// the person aimed, so a card takes it only where the card itself stood all that time: a row that
/// comes or goes above moves the whole page, and another card is then under the finger that lands.
struct CardAim {
  private struct Change {
    /// Where the card stood before it; nil when it was not there, or not ready.
    let from: CGRect?
    let at: Date
    /// How long afterwards a finger can still be on its way to what stood there.
    let wait: TimeInterval
  }

  private var changes: [Change] = []

  /// The card came to where it stands, from `from`. A person who moved the page (a scroll) or
  /// brought the card (a tap) sees where it stopped; a page that moved by itself surprises a hand on its way.
  mutating func changed(from: CGRect?, byPerson: Bool, at now: Date) {
    changes.removeAll { now.timeIntervalSince($0.at) >= $0.wait }
    changes.append(Change(from: from, at: now, wait: byPerson ? Tokens.Hold.settleSeconds : Tokens.Hold.aimSeconds))
  }

  /// Whether a press at `finger` (nil: a key, which has no place) is meant for the card in `frame`.
  /// Never outside it: iOS gives a touch in the gap between two cards to the nearer one.
  func takes(_ finger: CGPoint?, in frame: CGRect, at now: Date) -> Bool {
    if let finger, !frame.contains(finger) { return false }
    return changes.allSatisfy { change in
      if now.timeIntervalSince(change.at) >= change.wait { return true }
      guard let finger, let from = change.from else { return false }
      return from.contains(finger)
    }
  }
}
