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
  /// Drawn on the tile in place of `symbol`.
  var glyph: DesignGlyph?
  let tone: Tone
  let held: Bool
  let doneLine: Text
  let busy: Text
  let busyLine: Text
  /// `doneLine` stands under the button from the send on, not only once the command is done.
  var doneLineOnceSent = false
  /// The check a tap opens ("Face ID"), as its second line.
  var asks: Text?

  /// The line under the button in `phase`, and the one it also keeps room for: the line changes and
  /// nothing below it moves.
  func lines(in phase: ActionCard.Phase) -> (shown: Text, kept: Text) {
    let past = phase == .done || (phase == .loading && doneLineOnceSent)
    return past ? (doneLine, consequence) : (consequence, doneLine)
  }

  /// The drawing on the tile: a ready card's own; a refusal and a done card show their SF Symbol.
  func drawing(in phase: ActionCard.Phase, refused: Bool) -> DesignGlyph? {
    phase == .ready && !refused ? glyph : nil
  }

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
    case .ready where held: .plain(Text(holding ? ButtonText.keepHolding : ButtonText.hold))
    case .ready: asks.map(ButtonLine.plain)
    case .loading: .plain(busyLine)
    case .done: nil
    }
  }
}
