import Foundation

/// What the bot holds of the chart's symbol, as the chart draws it: the open position of the live
/// status, or in a replay the one it held at the minute shown.
public struct ChartHolding: Equatable, Sendable {
  public let quantity: DecimalString
  public let entryPrice: DecimalString
  public let openedAt: Date
  /// When the purchase filled.
  public let boughtAt: Date
  public let stop: Decimal?
  /// How the stop stands at the broker; nil in a replay, which knows only its price.
  public let stopState: StopState?
  /// The stop's state and its name where it is said in words, "closing" while the bot sells the
  /// position (`StatusV1.coverState`); nil in a replay.
  public let coverState: StopState?
  public let coverTitle: String?
  /// The open result at the minute shown, in USD; nil outside a replay, where the live bid gives it.
  public let result: Decimal?

  /// `status`: the bot's status the position is from.
  public init(_ position: Position, in status: StatusV1?) {
    quantity = position.quantity
    entryPrice = position.entryPrice
    openedAt = position.openedAt.date
    boughtAt = (position.entry.filledAt ?? position.openedAt).date
    stop = position.stop.price?.value
    stopState = position.stop.state
    coverState = status?.coverState(position) ?? position.stop.state
    coverTitle = status?.coverTitle(position) ?? Board.stopStateTitle(position.stop.state)
    result = nil
  }

  public init(_ position: ChartReplay.Position) {
    quantity = position.trade.quantity
    entryPrice = position.trade.entryPrice
    openedAt = position.trade.openedAt.date
    boughtAt = position.trade.openedAt.date
    stop = position.stop
    stopState = nil
    coverState = nil
    coverTitle = nil
    result = position.result
  }

  /// The stop protects the position. A replayed stop is drawn as a finished trade's: as one.
  public var isProtected: Bool { stopState?.isProtected ?? true }
}
