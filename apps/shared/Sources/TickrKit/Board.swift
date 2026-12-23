import Foundation

/// Presentation facts derived from a status document, shared by the apps. Pure, so tests pin them.
public enum Board {
  /// Closed trades of the day split into wins and losses, plus the day's result: after the
  /// broker's fees once the bot reports them, else before them (`beforeFees`).
  public struct DayStats: Equatable, Sendable {
    public let trades: Int
    public let wins: Int
    public let losses: Int
    public let resultUsd: Decimal
    /// The result does not count the broker's fees yet: a recorded day with a trade whose fees
    /// are not recorded (its summary is gross), or today before the bot has read every fill's
    /// fees. False without trades.
    public let beforeFees: Bool

  }

  public static func dayStats(_ status: StatusV1) -> DayStats {
    let results = status.tradesToday.map(\.resultUsd.value)
    return DayStats(
      trades: results.count,
      wins: results.filter { $0 > 0 }.count,
      losses: results.filter { $0 < 0 }.count,
      resultUsd: status.resultTodayUsd.value, beforeFees: status.resultBeforeFees)
  }

  /// A day's result in its two parts, as the Today ring draws them (board PTodayRing): the
  /// closed trades' and the open positions' at their current price. Each part's share of the ring
  /// is its size against both parts together; its colour is its sign.
  public struct DayParts: Equatable, Sendable {
    public let closed: Decimal
    public let open: Decimal

    public init(closed: Decimal, open: Decimal) {
      self.closed = closed
      self.open = open
    }

    /// The day's result: closed plus open.
    public var total: Decimal { closed + open }
    /// The closed part's share of the ring, 0 when both parts are 0 (an empty track).
    public var closedShare: Double { share(closed) }
    /// The open part's share of the ring, 0 when both parts are 0.
    public var openShare: Double { share(open) }

    /// The legend beside the ring, one line per part with `amount` its signed dollars:
    /// "Closed −$37.84", "Open +$158.90", each with its part's result for the dot's colour; a zero
    /// part is left out, so a day with neither has no line.
    public func legend(_ amount: (Decimal) -> String) -> [(text: String, result: Decimal)] {
      [(closed, L10n.dayPartsClosed), (open, L10n.dayPartsOpen)]
        .filter { $0.0 != 0 }
        .map { (String(localized: $0.1(amount($0.0))), $0.0) }
    }

    /// Both parts in words with `amount` their signed dollars, a zero one too: "Closed $0.00",
    /// "Open +$16.53".
    public func words(_ amount: (Decimal) -> String) -> [String] {
      [L10n.dayPartsClosed(amount(closed)), L10n.dayPartsOpen(amount(open))].map { String(localized: $0) }
    }

    private func share(_ part: Decimal) -> Double {
      let whole = abs(closed) + abs(open)
      guard whole > 0 else { return 0 }
      return NSDecimalNumber(decimal: abs(part) / whole).doubleValue
    }
  }

  /// Today's result in its parts: the closed trades' (`StatusV1.resultTodayUsd`) and every open
  /// position's unrealized result in `open`, by symbol, the same figure its row shows. Nil while
  /// any open position has no current price: the closed part alone would show a wrong day, and a
  /// partial sum too, so the figure waits ("—") until every price is in.
  public static func todayParts(_ status: StatusV1, open: [String: Decimal]) -> DayParts? {
    let marked = status.positions.compactMap { open[$0.symbol] }
    guard marked.count == status.positions.count else { return nil }
    return DayParts(closed: status.resultTodayUsd.value, open: marked.reduce(0, +))
  }

  /// The parts a legend is laid out with while `todayParts` waits for prices: the closed part as
  /// read and, while any position is open, an open part of `sample` dollars, so the legend has
  /// its final lines from the first frame and the figures fill in place.
  public static func todayPartsWaiting(_ status: StatusV1, sample: Decimal) -> DayParts {
    DayParts(closed: status.resultTodayUsd.value, open: status.positions.isEmpty ? 0 : sample)
  }

  /// Today's result with the open positions at their current price (`todayParts`); nil while
  /// any open position has no current price.
  public static func todayResult(_ status: StatusV1, open: [String: Decimal]) -> Decimal? {
    todayParts(status, open: open)?.total
  }

  /// A recorded day's numbers, as GET /days summarizes it.
  public static func dayStats(_ day: DaySummary) -> DayStats {
    DayStats(
      trades: day.trades, wins: day.wins, losses: day.losses, resultUsd: day.resultUsd.value,
      beforeFees: day.trades > 0 && day.resultNetUsd == nil)
  }

  /// Every open position, in the order the bot lists them.
  public static func positions(_ status: StatusV1) -> [Position] {
    status.positions
  }

  /// One thing that happened, for the event ticker and the journal.
  public struct Event: Identifiable, Equatable, Sendable {
    public enum Tone: Equatable, Sendable { case teal, green, blue, amber, violet, red, muted }

    public let id: String
    public let time: Date
    public let tag: String
    public let text: String
    public let tone: Tone
    /// The symbol a journal line sold whole (`Board.journal`); nil for any other event.
    public let sold: String?
    /// Why the shares were sold, when the person should know ("stopped out").
    public let note: String?
    /// What the sale made, once a closed trade is found for it (`Board.withResults`).
    public internal(set) var result: Decimal?

    /// Public for an event made outside `Board` (a recorded day's trade as the Mac's ticker shows
    /// it), so a tap on it finds its journal line (`Board.focus`).
    public init(
      id: String, time: Date, tag: String, text: String, tone: Tone, sold: String? = nil, note: String? = nil
    ) {
      self.id = id
      self.time = time
      self.tag = tag
      self.text = text
      self.tone = tone
      self.sold = sold
      self.note = note
    }

    /// The tag in plain words for a line of the journal: "Stop set", not the ticker's "STOP SET".
    public var plainTag: String {
      let lower = tag.lowercased(with: .current)
      guard let first = lower.first else { return lower }
      return String(first).uppercased(with: .current) + lower.dropFirst()
    }
  }

  /// Event id parts: `trade-<index>-enter`, `trade-<index>-exit`, `position-<symbol>-open`,
  /// `position-<symbol>-stop`, `fence-<kind>` and `command-<id>`. Ids only sort and identify rows.
  static let tradeID = "trade-"
  static let positionID = "position-"
  static let fenceID = "fence-"
  static let commandID = "command-"
  static let refusalID = "refusal-"
  static let enterID = "-enter"
  static let exitID = "-exit"
  static let openID = "-open"
  static let stopID = "-stop"

  /// Everything the status document says happened today, newest first: entries and exits of
  /// closed trades, the open position and its stop, fences, and operator command results.
  /// Status v1 has no time for the stop itself, so the position's stop event carries the
  /// position's `openedAt`.
  public static func events(_ status: StatusV1) -> [Event] {
    var events: [Event] = []
    for (index, trade) in status.tradesToday.enumerated() {
      events.append(Event(
        id: "\(tradeID)\(index)\(enterID)", time: trade.openedAt.date, tag: String(localized: L10n.tagEnter),
        text: String(localized: L10n.eventQuantityAt(trade.symbol, trade.quantity.text, trade.entryPrice.text)),
        tone: .teal))
      let result = trade.resultUsd.value
      events.append(Event(
        id: "\(tradeID)\(index)\(exitID)", time: trade.closedAt.date,
        tag: journalReason(trade.exitReason)?.uppercased() ?? String(localized: L10n.journalClosed),
        text: String(localized: L10n.eventExitAt(trade.symbol, trade.exitPrice.text, signed(trade.resultUsd))),
        tone: exitTone(trade.exitReason, result: result)))
    }
    for position in status.positions {
      events.append(Event(
        id: "\(positionID)\(position.symbol)\(openID)", time: position.openedAt.date,
        tag: String(localized: L10n.tagOpen),
        text: String(localized: L10n.eventQuantityAt(position.symbol, position.quantity.text, position.entryPrice.text)),
        tone: .teal))
      events.append(Event(
        id: "\(positionID)\(position.symbol)\(stopID)", time: position.openedAt.date,
        // While the bot sells the position its stop is off on purpose: the event says the close, amber.
        tag: status.isClosing(position.symbol) ? String(localized: CloseStepText.closing) : stopTag(position.stop.state),
        text: "\(position.symbol) \(position.stop.price?.text ?? String(localized: L10n.noPrice))",
        tone: position.stop.state.isProtected ? .green : status.isClosing(position.symbol) ? .amber : .red))
    }
    for fence in status.fences {
      events.append(Event(
        id: "\(fenceID)\(fence.kind)", time: fence.since.date, tag: String(localized: L10n.tagFence),
        text: fenceText(fence, status: status), tone: .amber))
    }
    // The bot keeps its latest commands across days: only today's belong in today's events.
    let today = WireDate(newYorkDateOf: status.writtenAt.date)
    for record in status.recentCommands where WireDate(newYorkDateOf: record.processedAt.date) == today {
      events.append(Event(
        id: "\(commandID)\(record.commandId)", time: record.processedAt.date,
        tag: String(localized: record.outcome == .done ? L10n.tagDone : L10n.tagRefused),
        text: commandTitle(record.kind) + (record.causeText.map { ": \($0)" } ?? ""),
        tone: commandTone(record.outcome)))
    }
    return events.sorted { $0.time == $1.time ? $0.id > $1.id : $0.time > $1.time }
  }

  /// A command that was done reads blue; a refused one amber: the bot said no and nothing
  /// changed, which is no danger (red is kept for danger).
  static func commandTone(_ outcome: CommandOutcome) -> Event.Tone {
    outcome == .done ? .blue : .amber
  }

  /// Joins the parts of a client order id ("<prefix><run>-<trade>-<leg><n>",
  /// src/tickr/engine/core.py `_client_order_id`), so a fence keyed by a trade id finds the
  /// position whose order carries it.
  static let orderIDSeparator = "-"

  /// The symbol a fence is about: the open position, or else today's closed trade, whose entry
  /// or stop order id is the fence's key or carries it as its trade id. A fence raised while a
  /// position was unprotected still names it after the exit. Nil when nothing matches (never
  /// guessed).
  public static func fenceSymbol(_ fence: Fence, status: StatusV1) -> String? {
    let parts = fence.kind.split(separator: Fence.keySeparator, maxSplits: 1)
    guard parts.count > 1 else { return nil }
    let key = String(parts[1])
    let trade = orderIDSeparator + key + orderIDSeparator
    func matches(_ ids: [String?]) -> Bool {
      let ids = ids.compactMap { $0 }
      return ids.contains(key) || ids.contains { $0.contains(trade) }
    }
    if let open = status.positions.first(where: { matches([$0.entry.clientOrderId, $0.stop.clientOrderId]) }) {
      return open.symbol
    }
    return status.tradesToday.first { matches([$0.entry.clientOrderId]) }?.symbol
  }

  /// A fence's title for a person: the symbol it is about in place of the bot's key, when known.
  public static func fenceTitle(_ fence: Fence, status: StatusV1) -> String {
    ApiText.fence(fence, symbol: fenceSymbol(fence, status: status))
  }

  /// A fence in words for the event line and the flow card: the symbol it is about first when
  /// known, then what it is and what it says.
  public static func fenceText(_ fence: Fence, status: StatusV1) -> String {
    ApiText.fenceWithDetail(fence, symbol: fenceSymbol(fence, status: status))
  }

  /// Between a refused symbol and why it was refused.
  public static let refusalGap = " "

  /// The newest thing that happened today, for the event line: the first of `events(status)` or
  /// the latest risk refusal in `skipped`, whichever came later. The status does not list
  /// refusals, but a refused entry is an event too.
  public static func latestEvent(_ status: StatusV1, skipped: SkippedV1?) -> Event? {
    let event = events(status).first
    let refusal = skipped?.signals.filter { $0.admission == .refused }.max { $0.at.date < $1.at.date }.map {
      Event(id: "\(refusalID)\($0.symbol)", time: $0.at.date, tag: String(localized: L10n.tagRefused),
        text: [$0.symbol, FlowBoard.note($0)].compactMap { $0 }.joined(separator: refusalGap), tone: .amber)
    }
    guard let event, let refusal else { return event ?? refusal }
    return refusal.time > event.time ? refusal : event
  }

  public static func stopTag(_ state: StopState) -> String {
    switch state {
    case .verified: return String(localized: L10n.stopVerified)
    case .pending: return String(localized: L10n.stopPending)
    case .missing: return String(localized: L10n.stopMissing)
    case .unknown: return String(localized: L10n.stopUnknown)
    case .watched: return String(localized: L10n.stopWatched)
    }
  }

  /// A stop state in a sentence ("missing", "pending"), in the person's language.
  public static func stopStateTitle(_ state: StopState) -> String {
    switch state {
    case .verified: return String(localized: L10n.stateVerified)
    case .pending: return String(localized: L10n.statePending)
    case .missing: return String(localized: L10n.stateMissing)
    case .unknown: return String(localized: L10n.stateUnknown)
    case .watched: return String(localized: L10n.stateWatched)
    }
  }

  /// Why a trade closed (`exit_reason`, a protocol value), in the person's language. A reason this
  /// app does not know is shown as it arrived, never guessed.
  public static func exitReasonTitle(_ raw: String) -> String {
    guard let reason = ExitReason(rawValue: raw) else { return raw }
    return String(localized: reason.title)
  }

  /// How an exit reads apart from its result: an ordinary exit (a stop hit, the strategy's own
  /// exit, the operator closing one trade, a hold that ran out), a forced close the bot or the
  /// operator made to stay safe, or a failure to keep the position protected.
  public enum ExitKind: Sendable, Equatable {
    case ordinary
    case forced
    case protectionFailure
  }

  /// The kind of an exit reason; a reason this app does not know is treated as forced, so it is
  /// never shown as an ordinary win.
  public static func exitKind(_ raw: String) -> ExitKind {
    guard let reason = ExitReason(rawValue: raw) else { return .forced }
    switch reason {
    case .stopRejected, .unprotectedTooLong: return .protectionFailure
    case .streamLost, .sessionFlatten, .operatorFlatten, .operatorInterrupt, .replayFlatten, .orderResolvedByOperator:
      return .forced
    case .stoppedOut, .strategyExit, .operatorExit, .entryNotFilled, .entryNotFilledInTime, .holdElapsed, .closed,
      .replayStop, .replayStrategyExit, .replayEndOfData:
      return .ordinary
    }
  }

  /// How a closed trade's reason tag reads (mockup v99, MacTrades and IOSActivity): the
  /// strategy's own exit, a stop hit, a failure to keep the position protected, or any other close
  /// (end of day, a plain close, the operator, a lost stream, an entry that never filled, a hold
  /// that ran out, a reason this app does not know). TickrDesign maps it to the tag's tone.
  public enum ExitLook: Sendable, Equatable, CaseIterable {
    case strategy
    case stoppedOut
    case protectionFailure
    case other
  }

  public static func exitLook(_ raw: String) -> ExitLook {
    switch ExitReason(rawValue: raw) {
    case .strategyExit, .replayStrategyExit: .strategy
    case .stoppedOut, .replayStop: .stoppedOut
    case .stopRejected, .unprotectedTooLong: .protectionFailure
    default: .other
    }
  }

  /// An exit event's tone: amber for a forced close and red for a protection failure whatever the
  /// result; an ordinary exit by its result's sign.
  public static func exitTone(_ raw: String, result: Decimal) -> Event.Tone {
    switch exitKind(raw) {
    case .protectionFailure: .red
    case .forced: .amber
    case .ordinary: result > 0 ? .green : result < 0 ? .red : .muted
    }
  }

  public static func commandTitle(_ kind: CommandKind) -> String {
    let titles: [CommandKind: LocalizedStringResource] = [
      .entryStopOn: L10n.commandPauseEntries, .entryStopOff: L10n.commandResumeEntries,
      .cancelOwnOrders: L10n.commandCancelOwnOrders, .flatten: L10n.commandFlatten, .stopBot: L10n.commandStopBot,
      .emergency: L10n.commandEmergency, .liveOn: L10n.commandLiveOn, .liveOff: L10n.commandLiveOff,
      .soldByHand: L10n.commandSoldByHand, .chooseAccount: L10n.commandChooseAccount,
    ]
    return String(localized: titles[kind] ?? L10n.commandOther)
  }

  /// The command's name in a notice, as the button it came from says it: the bot has one kind for
  /// closing one position and closing all, and one for cancelling one entry and all of them, and
  /// Close all is sent as its emergency command.
  public static func commandTitle(for command: OperatorCommand) -> String {
    switch command {
    case .flattenSymbol(let symbol): String(localized: CommandCardText.closeTitle(symbol))
    case .cancelEntry(let symbol): String(localized: CommandCardText.cancelTitle(symbol))
    case .emergency: commandTitle(.flatten)
    default: commandTitle(command.kind)
    }
  }

  static func signed(_ value: DecimalString) -> String {
    value.isNegative ? value.text : "+" + value.text
  }
}

/// The exit reasons the bot records for a closed trade (`trades.close_cause` in the bot's store),
/// and those of its replays (`tickr.replay.engine.ExitReason`: a what-if's trade),
/// one map for both, so neither is ever shown as its raw protocol value ("STRATEGY_EXIT").
enum ExitReason: String {
  case stoppedOut = "stopped-out"
  case strategyExit = "strategy-exit"
  case operatorExit = "operator-exit"
  case operatorFlatten = "operator-flatten"
  case operatorInterrupt = "operator-interrupt"
  case sessionFlatten = "session-flatten"
  case streamLost = "stream-lost"
  case stopRejected = "stop-rejected"
  case unprotectedTooLong = "unprotected-too-long"
  case entryNotFilled = "entry-not-filled"
  case entryNotFilledInTime = "entry-not-filled-in-time"
  case holdElapsed = "hold-elapsed"
  case closed
  /// The operator ended an order no broker read could settle (`tickr resolve-order`).
  case orderResolvedByOperator = "order-resolved-by-operator"
  /// A replay's trade (a what-if): its stop was hit.
  case replayStop = "stop"
  /// A replay's trade: the strategy's own exit.
  case replayStrategyExit = "strategy_exit"
  /// A replay's trade: flattened before the session's close.
  case replayFlatten = "flatten"
  /// A replay's trade still open when the captured bars ran out.
  case replayEndOfData = "end_of_data"

  var title: LocalizedStringResource {
    switch self {
    case .stoppedOut, .replayStop: return L10n.exitStoppedOut
    case .strategyExit, .replayStrategyExit: return L10n.exitStrategy
    case .operatorExit: return L10n.exitOperator
    case .operatorFlatten: return L10n.exitOperatorFlatten
    case .operatorInterrupt: return L10n.exitInterrupted
    case .sessionFlatten, .replayFlatten: return L10n.exitSessionEnd
    case .streamLost: return L10n.exitStreamLost
    case .stopRejected: return L10n.exitStopRejected
    case .unprotectedTooLong: return L10n.exitUnprotected
    case .entryNotFilled, .entryNotFilledInTime: return L10n.exitEntryNotFilled
    case .holdElapsed: return L10n.exitHoldElapsed
    case .closed: return L10n.exitClosed
    case .orderResolvedByOperator: return L10n.exitOrderResolved
    case .replayEndOfData: return L10n.exitEndOfData
    }
  }
}
