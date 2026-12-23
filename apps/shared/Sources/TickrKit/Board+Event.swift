import Foundation

extension Board {
  /// One thing that happened, for the event ticker and the journal.
  public struct Event: Identifiable, Equatable, Sendable {
    public enum Tone: Equatable, Sendable { case teal, green, blue, amber, violet, red, muted }

    public let id: String
    public let time: Date
    public let tag: String
    public let text: String
    public let tone: Tone
    /// The symbol a journal line sold whole (`Board.journal`); nil for any other event.
    public let sold: String?
    /// Why the shares were sold, when the person should know ("stopped out").
    public let note: String?
    /// What the sale made, once a closed trade is found for it (`Board.withResults`).
    public internal(set) var result: Decimal?

    /// Public for an event made outside `Board` (a recorded day's trade as the Mac's ticker shows
    /// it), so a tap on it finds its journal line (`Board.focus`).
    public init(
      id: String, time: Date, tag: String, text: String, tone: Tone, sold: String? = nil, note: String? = nil
    ) {
      self.id = id
      self.time = time
      self.tag = tag
      self.text = text
      self.tone = tone
      self.sold = sold
      self.note = note
    }

    /// The tag in plain words for a line of the journal: "Stop set", not the ticker's "STOP SET".
    public var plainTag: String {
      let lower = tag.lowercased(with: .current)
      guard let first = lower.first else { return lower }
      return String(first).uppercased(with: .current) + lower.dropFirst()
    }
  }
}
