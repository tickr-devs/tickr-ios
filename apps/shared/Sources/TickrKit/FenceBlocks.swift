import Foundation

extension Fence {
  /// The operator's own pause, which the bot also lists among its fences.
  var isPause: Bool { kindCase == .entryStop }
}

extension Sequence where Element == Fence {
  /// The fences that keep entries out for a reason of the bot's. The operator's own pause and the
  /// bot's stop are none of them: the pause control and the headline say those, and the records may
  /// agree while they stand.
  public var blocks: [Fence] {
    filter { !$0.isPause && $0.kindCase != .shuttingDown }
  }
}
