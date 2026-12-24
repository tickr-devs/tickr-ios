import Foundation

extension StatusV1 {
  /// Whether the bot is selling this position now: its close works and is not stuck. The bot
  /// cancels the broker stop on purpose before the sale, so the missing stop then is no alarm.
  /// Not while the bot does not run, nor while a fence that may hold up a close is on: a stop
  /// cancel the broker never confirmed keeps the close at its first step, and that must stay an
  /// alarm. The entry block says nothing here: it is about buying, and every close sets one.
  public func isClosing(_ symbol: String) -> Bool {
    guard botState == .running || botState == .stopping, let close = close(of: symbol), !close.step.stuck
    else { return false }
    return !fences.contains { Self.holdsClose($0, at: close.step) }
  }

  /// Fences a close goes on under: the operator's own positions and orders, what the close itself
  /// sets (its shares have no stop from the cancel to the sale), and those that only end buying.
  /// The market stream is one of these: a closing order in the regular session needs no price, and
  /// a position outside it that lost its watched stop has a fence of its own (`watchBlind`).
  static let closesUnder: Set<FenceKind> = [
    .foreignPosition, .foreignOrder, .closing, .unprotected,
    .entryStop, .stopsRefused, .diskLow, .marketFeedDown, .watchdogStarted, .brokerAccount, .accountChanging,
  ]

  /// Whether a fence may hold up a close at `step`: any but those of `closesUnder`, one unknown
  /// here too. A bot that shuts down lets a closing order work to its end, but starts none: it puts
  /// the stop back instead, so a missing stop then is an alarm until the order works.
  static func holdsClose(_ fence: Fence, at step: CloseStep) -> Bool {
    guard let kind = fence.kindCase else { return true }
    return !closesUnder.contains(kind) && !(kind == .shuttingDown && step == .selling)
  }

  /// Whether the fences on are no alarm: only the operator's pause, the bot's own stop of buying after
  /// refused stops, and shares without a stop for a moment (a sale took it off, or the broker still
  /// has to confirm the one of a new purchase), while every position is looked after or waits so.
  /// Past the bot's limit, or once a stop was refused, the wait is an alarm.
  public var fencesRaiseNoAlarm: Bool {
    let calm: Set<FenceKind> = [.entryStop, .stopsRefused, .closing, .unprotected]
    return !fences.isEmpty && fences.allSatisfy { $0.kindCase.map(calm.contains) == true }
      && positions.allSatisfy { isCovered($0) || awaitsItsStop($0) }
  }

  /// Whether the broker still has to confirm the stop of `position`, as after every purchase. Only
  /// while the bot runs (in any other state, one unknown here too, nobody may follow the stop) and
  /// has not seen stops refused in a row.
  private func awaitsItsStop(_ position: Position) -> Bool {
    position.stop.state == .pending && botState == .running && !fences.contains { $0.kindCase == .stopsRefused }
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

  /// A stop is missing or cannot be read, so every screen says it, not only the first. One only on
  /// its way to the broker does not count: every purchase passes through that.
  var lacksStop: Bool { positions.contains { !isCovered($0) && $0.stop.state != .pending } }

  /// Whether the broker still has to confirm the stop of `position`: every entry waits so for some
  /// seconds, amber wherever it shows. It is an alarm once the bot says that the wait is over its
  /// limit or that a stop was refused, and while the bot is stopped: nobody then follows it.
  public func stopIsOnItsWay(_ position: Position) -> Bool {
    let failed: Set<FenceKind> = [.unprotectedTimeout, .stopRejected, .stopsRefused]
    return position.stop.state == .pending && botState != .stopped && !fences.contains { fence in
      let name = String(fence.kind.prefix { $0 != Fence.keySeparator })
      return ApiText.fenceKindCase(name).map(failed.contains) ?? false
    }
  }

  /// The close whose steps stand where a position's stop does; nil while none is asked. Also nil when
  /// the position has no stop, or an unknown one, and the bot is not selling it (`isClosing`): the
  /// steps say that the stop is off on purpose or back on, and the missing stop has to be named
  /// instead. Not once the broker holds none of the position: nothing is left to protect.
  public func closeSteps(_ position: Position) -> PositionCloseV1? {
    guard let close = close(of: position.symbol) else { return nil }
    let bare = position.stop.state == .missing || position.stop.state == .unknown
    let held = mismatch(of: position.symbol)?.brokerHoldsNone != true
    return bare && held && !isClosing(position.symbol) ? nil : close
  }

  /// The positions an alarm has to name: not looked after, and not only waiting for the broker to
  /// confirm a new stop.
  public var withoutStop: [Position] { positions.filter { !isCovered($0) && !stopIsOnItsWay($0) } }

  /// The stop state each position counts with in a colour that sums them up: a position the bot is
  /// selling counts as pending (amber, under way), never as a missing stop.
  public func coverState(_ position: Position) -> StopState {
    isClosing(position.symbol) ? .pending : position.stop.state
  }

  /// How the open positions stand with their stops, for a row that counts those under one.
  public struct StopsCheck: Equatable, Sendable {
    /// What the row's mark says.
    public enum Mark: Sendable {
      /// Every position is under a stop.
      case passed
      /// The only positions without one are those the bot is selling.
      case underWay
      /// A position has neither a stop nor a sale under way.
      case failed
    }

    /// Positions under a stop; one being sold has none, so it is not counted.
    public let covered: Int
    public let total: Int
    public let mark: Mark
  }

  /// The stops of the open positions; nil without one.
  public var stopsCheck: StopsCheck? {
    guard !positions.isEmpty else { return nil }
    let covered = positions.count { $0.stop.state.isProtected }
    let mark: StopsCheck.Mark = covered == positions.count ? .passed
      : positions.allSatisfy(isCovered) ? .underWay : .failed
    return StopsCheck(covered: covered, total: positions.count, mark: mark)
  }

  /// `coverState` in a sentence: "closing" while the bot sells the position, else its stop's state.
  public func coverTitle(_ position: Position) -> String {
    isClosing(position.symbol) ? String(localized: L10n.stateClosing)
      : Board.stopStateTitle(position.stop.state)
  }
}

extension StatusResponseV1 {
  /// A running bot holds a position without a stop: every screen says so in the headline's words.
  /// false while the bot itself is down, when `Unattended` speaks for its positions.
  public var stopAlarmEverywhere: Bool {
    Unattended.make(self) == nil && status?.lacksStop == true
  }
}
