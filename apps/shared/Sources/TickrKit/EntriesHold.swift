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
  public var resumeLine: LocalizedStringResource {
    (entriesHold == .stopsRefused ? entryBlock?.stopsRefusedText : nil) ?? CommandCardText.resumeLine
  }
}

extension EntryBlock {
  /// The cause, also the fence's name, of the bot's own stop after refused broker stops.
  static let stopsRefused = "stops_refused"
  /// The values it carries: the broker's name and how many trades in a row.
  static let brokerParam = "broker"
  static let tradesParam = "trades"

  /// This block in words with its values; nil for another cause or without them (the bot's own
  /// text shows then).
  var stopsRefusedText: LocalizedStringResource? {
    guard cause == Self.stopsRefused, let broker = params[Self.brokerParam], let trades = params[Self.tradesParam]
    else { return nil }
    return L10n.stopsRefused(broker, trades)
  }
}
