import Foundation

extension Sequence where Element == Fence {
  /// The fences that keep entries out for a reason of the bot's. The operator's own pause is none
  /// of them: the pause control says it, and the records may agree while it stands.
  public var blocks: [Fence] {
    filter { fence in
      ApiText.fenceKindCase(String(fence.kind.prefix { $0 != Fence.keySeparator })) != .entryStop
    }
  }
}
