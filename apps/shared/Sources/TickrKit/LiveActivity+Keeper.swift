import Foundation

// Which card the phone keeps when iOS lists more than one Tickr Live Activity.
extension TickrActivityAttributes.ContentState {
  /// Which of the activities iOS lists (`listed`: whether each ended, and its content) the
  /// phone keeps when it shows more than one: the live one with the newest push (`pushedAt`,
  /// else `statusAt`), the last listed on a tie. The bot pushes to one update token per phone,
  /// so only the newest is still updated; any other is frozen and goes. Nil when none is live.
  public static func keeper(of listed: [(ended: Bool, content: Self)]) -> Int? {
    var kept: Int?
    for index in listed.indices where !listed[index].ended {
      if let current = kept, listed[current].content.freshness > listed[index].content.freshness { continue }
      kept = index
    }
    return kept
  }

  /// When the bot last pushed this content, else when its status was written; the oldest
  /// possible without either.
  fileprivate var freshness: Int { pushedAt ?? statusAt ?? .min }
}
