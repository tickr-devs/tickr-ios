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
  /// first: one Resume ends both. Read from the fence, not from the entry block: the block names one
  /// cause, and the fence stays on beside others.
  public var entriesHold: EntriesHold? {
    if entryStop { return .paused }
    return stopsRefusedFence == nil ? nil : .stopsRefused
  }

  private var stopsRefusedFence: Fence? { fences.first { $0.kindCase == .stopsRefused } }

  /// The line under Resume entries: why the bot stopped buying, else what Resume does.
  public var resumeLine: String {
    let refused = entriesHold == .stopsRefused ? stopsRefusedFence : nil
    return refused.flatMap { FenceReason.stopsRefused.text($0.params) } ?? String(localized: CommandCardText.resumeLine)
  }
}

extension EntryBlock {
  /// This block in words with its values, as the fence says it; nil for another cause or without them.
  var stopsRefusedText: String? {
    cause == FenceKind.stopsRefused.rawValue ? FenceReason.stopsRefused.text(params) : nil
  }
}
