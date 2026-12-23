import SwiftUI
import TickrKit

/// What an action card shows.
struct ActionCardContent {
  let title: Text
  let done: Text
  let consequence: Text
  /// False: the title stands alone in every phase.
  let consequenceShown: Bool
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

  func line(in phase: ActionCard.Phase) -> Text {
    switch phase {
    case .ready: consequence
    case .loading: busyLine
    case .done: doneLine
    }
  }

  /// HOLD tells how to press, so it shows only while the card can be pressed.
  func showsHold(in phase: ActionCard.Phase) -> Bool { held && phase == .ready }
}
