import Foundation

extension Fence {
  /// What raised it, without the part after the separator ("foreign-position:EFGH"); nil for a kind
  /// newer than the app.
  var kindCase: FenceKind? { ApiText.fenceKindCase(String(kind.prefix { $0 != Self.keySeparator })) }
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
