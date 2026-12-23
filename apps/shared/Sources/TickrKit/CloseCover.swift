import Foundation

extension StatusV1 {
  /// Whether the bot is selling this position now: its close works and is not stuck. The bot
  /// cancels the broker stop on purpose before the sale, so the missing stop then is no alarm.
  /// Not while the bot does not run, nor while a fence that may hold up a close is on: a stop
  /// cancel the broker never confirmed keeps the close at its first step, and that must stay an
  /// alarm. The entry block says nothing here: it is about buying, and every close sets one.
  public func isClosing(_ symbol: String) -> Bool {
    guard botState == .running || botState == .stopping, !fences.contains(where: Self.holdsClose)
    else { return false }
    return close(of: symbol).map { !$0.step.stuck } ?? false
  }

  /// Fences a close goes on under: the operator's own positions and orders, what the close itself
  /// sets (its shares have no stop from the cancel to the sale), and those that only end buying.
  static let closesUnder: Set<FenceKind> = [
    .foreignPosition, .foreignOrder, .closing, .unprotected,
    .entryStop, .stopsRefused, .diskLow, .watchdogStarted, .brokerAccount, .accountChanging,
  ]

  /// Whether a fence may hold up a close: any but those of `closesUnder`, one unknown here too.
  static func holdsClose(_ fence: Fence) -> Bool {
    let name = fence.kind.split(separator: Fence.keySeparator, maxSplits: 1).first.map(String.init) ?? fence.kind
    return ApiText.fenceKindCase(name).map { !closesUnder.contains($0) } ?? true
  }

  /// Whether a position is looked after: its stop protects it, or the bot is selling it.
  public func isCovered(_ position: Position) -> Bool {
    position.stop.state.isProtected || isClosing(position.symbol)
  }

  /// The stop state each position counts with in a colour that sums them up: a position the bot is
  /// selling counts as pending (amber, under way), never as a missing stop.
  public func coverState(_ position: Position) -> StopState {
    isClosing(position.symbol) ? .pending : position.stop.state
  }
}
