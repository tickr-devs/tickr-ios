import TickrKit

/// When a close can be said to be done (`CommandDesk.outcomes`): its record only says that the bot
/// took it.
extension OperatorCommand {
  /// Whether the command closes positions.
  var sells: Bool {
    switch self {
    case .flattenSymbol, .flatten, .emergency: true
    default: false
    }
  }

  /// Whether anything this close was to sell is still open.
  func leavesOpen(_ status: StatusV1) -> Bool {
    guard case .flattenSymbol(let symbol) = self else { return !status.positions.isEmpty }
    return status.positions.contains { $0.symbol == symbol }
  }

  /// Whether the notices of the sales of `symbols` say this close is done.
  func isSaid(bySalesOf symbols: Set<String>) -> Bool {
    guard case .flattenSymbol(let symbol) = self else { return !symbols.isEmpty }
    return symbols.contains(symbol)
  }
}
