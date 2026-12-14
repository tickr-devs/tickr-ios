import Foundation

extension StatusV1 {
  /// Whether the bot is selling this position now: its close works and is not stuck. The bot
  /// cancels the broker stop on purpose before the sale, so the missing stop then is no alarm.
  /// Not while a fence or an entry block asks for the operator: a stop cancel the broker never
  /// confirmed keeps the close at its first step, and that must stay an alarm.
  public func isClosing(_ symbol: String) -> Bool {
    guard fences.isEmpty, entryBlock?.attention != true else { return false }
    return close(of: symbol).map { !$0.step.stuck } ?? false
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
