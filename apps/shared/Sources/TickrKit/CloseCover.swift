import Foundation

extension StatusV1 {
  /// Whether the bot is selling this position now: its close works and is not stuck. The bot
  /// cancels the broker stop on purpose before the sale, so the missing stop then is no alarm.
  /// Not while a fence (other than the operator's own positions or orders) or an entry block
  /// asks for the operator: a stop cancel the broker never confirmed keeps the close at its first
  /// step, and that must stay an alarm. The stop after refused broker stops only ends buying.
  public func isClosing(_ symbol: String) -> Bool {
    guard !fences.contains(where: Self.holdsClose), entryBlock?.attention != true || entriesHold == .stopsRefused
    else { return false }
    return close(of: symbol).map { !$0.step.stuck } ?? false
  }

  /// Fences about the operator's own positions and orders, which say nothing of the bot's close.
  static let operatorOwn: Set<FenceKind> = [.foreignPosition, .foreignOrder]

  /// Whether a fence may hold up a close: any but one about the operator's own positions or orders.
  static func holdsClose(_ fence: Fence) -> Bool {
    let name = fence.kind.split(separator: Fence.keySeparator, maxSplits: 1).first.map(String.init) ?? fence.kind
    if name.replacing("-", with: "_") == EntryBlock.stopsRefused { return false }
    return ApiText.fenceKindCase(name).map { !operatorOwn.contains($0) } ?? true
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
