import Foundation

extension Board {
  /// Seconds apart an event of the status (or a recorded trade) and its journal line may be: the
  /// status and the journal each stamp the same fill or command with their own reading of the
  /// clock, a moment apart. A line further away is another event.
  public static let focusWindow: TimeInterval = 5

  /// Between the symbol that opens an event's text and the rest ("ABCD 100 @ 4.11").
  static let wordSeparator: Character = " "

  /// Whether `event` is a refused entry from the day's signals (`latestEvent`): it is listed with
  /// the signals not taken, not in the journal.
  public static func isRefusal(_ event: Event) -> Bool {
    event.id.hasPrefix(refusalID)
  }

  /// The id of the journal line among `lines` that tells of `event` (a ticker's event): the line
  /// with the same id; else, within `focusWindow`, the closest in time among the lines that open
  /// with the same first word (the symbol, or a command's title) and tone, then the same first word.
  /// A line about another symbol is never picked, even of the same tone. Nil when no such line is
  /// that close (never guessed): the journal then opens without a line picked.
  public static func focus(of event: Event, in lines: [Event]) -> String? {
    if lines.contains(where: { $0.id == event.id }) { return event.id }
    let near = lines.filter { abs($0.time.timeIntervalSince(event.time)) <= focusWindow }
    let word = firstWord(event.text)
    let ranks: [(Event) -> Bool] = [
      { firstWord($0.text) == word && $0.tone == event.tone },
      { firstWord($0.text) == word },
    ]
    for rank in ranks {
      let closest = near.filter(rank).min {
        abs($0.time.timeIntervalSince(event.time)) < abs($1.time.timeIntervalSince(event.time))
      }
      if let closest { return closest.id }
    }
    return nil
  }

  private static func firstWord(_ text: String) -> Substring {
    text.split(separator: wordSeparator, maxSplits: 1).first ?? ""
  }
}
