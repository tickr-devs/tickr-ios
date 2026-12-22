import Foundation

extension StatusV1 {
  /// Whether the bot is selling this position now: its close works and is not stuck. The bot
  /// cancels the broker stop on purpose before the sale, so the missing stop then is no alarm.
  /// Not while a fence (other than the operator's own positions or orders) or an entry block
  /// asks for the operator: a stop cancel the broker never confirmed keeps the close at its first
  /// step, and that must stay an alarm.
  public func isClosing(_ symbol: String) -> Bool {
    guard !fences.contains(where: Self.holdsClose), entryBlock?.attention != true else { return false }
    return close(of: symbol).map { !$0.step.stuck } ?? false
  }

  /// Fences about the operator's own positions and orders, which say nothing of the bot's close.
  static let operatorOwn: Set<FenceKind> = [.foreignPosition, .foreignOrder]

  /// Whether a fence may hold up a close: any but one about the operator's own positions or orders.
  static func holdsClose(_ fence: Fence) -> Bool {
    let name = fence.kind.split(separator: Fence.keySeparator, maxSplits: 1).first.map(String.init) ?? fence.kind
    return ApiText.fenceKindCase(name).map { !operatorOwn.contains($0) } ?? true
  }

  /// Whether a position is looked after: its stop protects it, or the bot is selling it.
  public func isCovered(_ position: Position) -> Bool {
    position.stop.state.isProtected || isClosing(position.symbol)
  }

  /// The position to warn about first: of those not looked after, the first with no stop, then
  /// one whose stop is unknown, then one whose stop waits for the broker.
  public var leastCovered: Position? {
    let open = positions.filter { !isCovered($0) }
    return open.first { $0.stop.state == .missing } ?? open.first { $0.stop.state == .unknown } ?? open.first
  }

  /// The stop state each position counts with in a colour that sums them up: a position the bot is
  /// selling counts as pending (amber, under way), never as a missing stop.
  public func coverState(_ position: Position) -> StopState {
    isClosing(position.symbol) ? .pending : position.stop.state
  }
}
