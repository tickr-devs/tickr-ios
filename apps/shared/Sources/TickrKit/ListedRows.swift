import Foundation

/// A document whose rows the cards list (watched symbols, fast movers, positions, journal lines):
/// one key per row, one array per list it holds. Two reads of it with the same keys differ only
/// inside rows; with other keys a row came or went, and the cards change height (`RowMotion`).
public protocol ListedRows {
  /// The rows' keys, list by list, in the document's order.
  var rowKeys: [[String]] { get }
}

extension WatchingV1: ListedRows {
  public var rowKeys: [[String]] { [rows.map(\.symbol)] }
}

extension MoversV1: ListedRows {
  public var rowKeys: [[String]] { [movers.map(\.symbol)] }
}

/// Only the stops: the funnel's chips move in their own strip and its stages are fixed.
extension FlowV1: ListedRows {
  public var rowKeys: [[String]] { [stops.map(\.tradeId)] }
}

extension SkippedV1: ListedRows {
  public var rowKeys: [[String]] { [signals.map(\.symbol)] }
}

extension DayEventsV1: ListedRows {
  public var rowKeys: [[String]] { [events.map { String($0.seq) }] }
}

/// Open positions, working entries, closed trades and recent commands: the lists the status
/// fills on Home, Overview and Positions.
extension StatusV1: ListedRows {
  public var rowKeys: [[String]] {
    [positions.map(\.symbol), workingEntries.map(\.symbol), tradesToday.map(\.symbol),
      recentCommands.map(\.commandId)]
  }
}

/// A response without a status lists no rows.
extension StatusResponseV1: ListedRows {
  public var rowKeys: [[String]] { status?.rowKeys ?? [] }
}

extension Array: ListedRows where Element: Identifiable, Element.ID == String {
  public var rowKeys: [[String]] { [map(\.id)] }
}
