import Foundation

/// Why the bot opens nothing until the operator resumes entries.
public enum EntriesHold: Hashable, Sendable {
  /// The operator paused entries.
  case paused
  /// The bot stopped buying: the broker refused the stops of several trades in a row.
  case stopsRefused
}

extension StatusV1 {
  /// What Resume entries would end now; nil while nothing waits for it. The operator's pause comes
  /// first: one Resume ends both.
  public var entriesHold: EntriesHold? {
    if entryStop { return .paused }
    return entryBlock?.cause == EntryBlock.stopsRefused ? .stopsRefused : nil
  }

  /// The line under Resume entries: why the bot stopped buying, else what Resume does.
  public var resumeLine: String {
    (entriesHold == .stopsRefused ? entryBlock?.stopsRefusedText : nil) ?? String(localized: CommandCardText.resumeLine)
  }
}

extension EntryBlock {
  /// The cause, also the fence's name, of the bot's own stop after refused broker stops.
  static let stopsRefused = FenceKind.stopsRefused.rawValue

  /// This block in words with its values, as the fence says it; nil for another cause or without them.
  var stopsRefusedText: String? {
    cause == Self.stopsRefused ? FenceReason.stopsRefused.text(params) : nil
  }
}
