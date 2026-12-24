import SwiftUI
import TickrKit

/// What an action card shows.
struct ActionCardContent {
  let title: Text
  /// The title on a small button in a card's header; nil on a full one.
  let compact: Text?
  let done: Text
  let consequence: Text
  let symbol: String
  let tone: Tone
  let held: Bool
  let doneLine: Text
  let busy: Text
  let busyLine: Text

  func title(in phase: ActionCard.Phase) -> Text {
    switch phase {
    case .ready: title
    case .loading: busy
    case .done: done
    }
  }

  /// The title on the button. A small one has no room for its words side by side, so while it is held
  /// "Keep holding" takes the title's place, and on its way its spinner says it.
  func shownTitle(in phase: ActionCard.Phase, holding: Bool) -> Text {
    guard let compact, phase != .done else { return title(in: phase) }
    return holding ? Text(ButtonText.keepHolding) : compact
  }

  /// The button's second line: how to press it, then what it waits for; nothing once done.
  func line(in phase: ActionCard.Phase, holding: Bool) -> ButtonLine? {
    if compact != nil {
      return phase == .ready && held && !holding ? .plain(Text(ButtonText.hold)) : nil
    }
    return switch phase {
    case .ready: held ? .plain(Text(holding ? ButtonText.keepHolding : ButtonText.hold)) : nil
    case .loading: .plain(busyLine)
    case .done: nil
    }
  }
}
