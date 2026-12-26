import Foundation

/// The sales that belong together: those of closes that worked at the same time, as Close all's do.
/// Each notice names every one so far, so the last says all that was sold and what it made, also
/// when the sales end one by one over several reads of the status.
public struct SoldTogether: Sendable {
  private var trades: [Trade] = []

  public init() {}

  /// Another bot, or the demo day, is read from now on: a sale of the one before is never named or
  /// summed with its sales.
  public mutating func forget() { trades = [] }

  /// The sales to name after this read: all of the group once one more ended with it, else none.
  /// The group ends when no close works any more.
  public mutating func read(previous: StatusV1?, fresh: StatusV1?) -> [Trade] {
    guard let fresh else { return [] }
    let ended = PositionCloseV1.finished(previous: previous, fresh: fresh)
    trades += ended
    defer { if fresh.closes.allSatisfy(\.step.stuck) { trades = [] } }
    return ended.isEmpty ? [] : trades
  }
}
