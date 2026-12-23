import Foundation

// What a pressed bot command is doing until the bot itself says it is done: the action cards of
// both apps follow it by these rules. Pure logic over the status and the System card's answer.

/// What a card sends: a command to the bot, or Start, which the API passes to the bot's host.
public enum CommandPress: Hashable, Sendable {
  case command(OperatorCommand)
  case start
}

/// Follows sent commands across reads until the bot confirms or refuses each. A command the API
/// queued has not happened yet: the bot takes it on its next pass, and a stop, a close or a start
/// goes on for a while after that.
public struct CommandFollow: Equatable, Sendable {
  /// Where a followed command stands.
  public enum Step: Equatable, Sendable {
    /// Queued; the bot has not taken it yet.
    case waiting
    /// A close the bot took: its shares are being sold.
    case selling
    /// A stop the bot took: it finishes its orders.
    case finishing
    /// Start: the bot's host runs the checks before the start.
    case checking
    /// Start: the bot is up and reads its positions at the broker.
    case recovering
  }

  /// How following a command ended.
  public enum Result: Equatable, Sendable {
    /// The bot's own record or state says it is carried out.
    case done
    /// The bot refused it, its checks stopped the start, or it was never taken: why.
    case refused(String)
    /// The bot took it and nothing more will be said of it (it went silent, or the position's own
    /// steps show what is left): the card is ready again.
    case gone
  }

  public struct Ended: Equatable, Sendable {
    public let press: CommandPress
    /// The command's id; nil for Start.
    public let id: String?
    public let result: Result
  }

  struct Followed: Equatable, Sendable {
    let id: String?
    let requestedAt: Date
    var step: Step
    /// When the bot wrote the status that moved a close to `selling`: only a later one can end it.
    var movedAt: Date?
    /// A start with no answer within the bot's command age: still followed, but Start can be
    /// pressed again.
    var overdue = false
    /// When the bot's command age limit passes, by the bot's clock; nil while the limit is unknown.
    var until: Date?

    init(id: String?, requestedAt: Date, step: Step, maxAge: Decimal?) {
      self.id = id
      self.requestedAt = requestedAt
      self.step = step
      until = maxAge.map { requestedAt.addingTimeInterval(NSDecimalNumber(decimal: $0).doubleValue) }
    }
  }

  private(set) var followed: [CommandPress: Followed] = [:]

  public init() {}

  /// Whether `command` is followed to the bot's own answer. The rest are done once queued: a
  /// cancelled entry has its own watch (`EntryCancelWatch`).
  public static func follows(_ command: OperatorCommand) -> Bool {
    switch command {
    case .entryStop, .flatten, .flattenSymbol, .emergency, .stopBot, .stopBotMode, .soldByHand, .chooseAccount: true
    case .cancelOwnOrders, .cancelEntry: false
    }
  }

  /// The API queued `command` as `record`. The bot refuses one older than `maxAge` seconds (its
  /// settings); nil while they are unread: then only its own answer ends the wait.
  public mutating func queued(_ command: OperatorCommand, _ record: CommandV1, maxAge: Decimal?) {
    guard Self.follows(command) else { return }
    followed[.command(command)] = Followed(id: record.commandId, requestedAt: record.requestedAt.date, step: .waiting,
      maxAge: maxAge)
  }

  /// The API asked the bot's host to start it.
  public mutating func started(_ answer: BotStartV1, maxAge: Decimal?) {
    followed[.start] = Followed(id: nil, requestedAt: answer.requestedAt.date, step: .checking, maxAge: maxAge)
  }

  /// Where `press` stands; nil when nothing is on its way (or a start is overdue).
  public func step(_ press: CommandPress) -> Step? {
    guard let entry = followed[press], !entry.overdue else { return nil }
    return entry.step
  }

  /// Whether anything is on its way.
  public var busy: Bool { followed.values.contains { !$0.overdue } }

  /// The press followed as the command `id`; nil when none is.
  public func press(_ id: String) -> CommandPress? { followed.first { $0.value.id == id }?.key }

  /// Whether a start is still followed, an overdue one too.
  public var followsStart: Bool { followed[.start] != nil }

  /// Forgets everything (the app switched to another bot).
  public mutating func forget() { followed = [:] }

  /// Takes a status read; returns what ended with it.
  public mutating func read(_ response: StatusResponseV1) -> [Ended] {
    var ended: [Ended] = []
    for (press, entry) in followed {
      var next = entry
      var result: Result?
      if let status = response.status {
        switch press {
        case .start: result = Self.start(&next, status)
        case .command(let command): result = Self.follow(command, &next, status, stale: response.stale)
        }
      }
      if result == nil { result = Self.lapse(press, &next, response) }
      // An overdue start is still followed: it may yet come.
      followed[press] = result == nil || next.overdue && !entry.overdue ? next : nil
      if let result { ended.append(Ended(press: press, id: entry.id, result: result)) }
    }
    return ended
  }

  /// Takes the System card's answer: its latest check run by the bot's own start, begun after the
  /// request, says why the bot did not start.
  public mutating func read(_ system: SystemV1) -> [Ended] {
    guard let entry = followed[.start], let check = system.morningCheck, check.job == .botStart,
      check.startedAt.date >= entry.requestedAt, check.blocksStart else { return [] }
    followed[.start] = nil
    return [Ended(press: .start, id: nil, result: .refused(Self.cause(check)))]
  }

  /// What a read after the bot's command age limit says of a command it does not settle: with no
  /// record in a current status written after the limit it can no longer run. A silent bot proves
  /// nothing (it may have taken the command before it went): the card is only ready again, and the
  /// status line says that the bot is silent. A start may still come, and is only no longer waited for.
  private static func lapse(_ press: CommandPress, _ entry: inout Followed, _ response: StatusResponseV1) -> Result? {
    guard let until = entry.until, !entry.overdue, response.servedAt.date >= until else { return nil }
    let noAnswer = Result.refused(String(localized: CommandCardText.noAnswer))
    if press == .start {
      // The bot is up and says so: the start goes on for as long as it keeps saying it.
      guard entry.step != .recovering || response.stale else { return nil }
      entry.overdue = true
      return noAnswer
    }
    guard entry.step == .waiting else { return nil }
    guard !response.stale, let status = response.status else { return .gone }
    return status.writtenAt.date >= until ? noAnswer : nil
  }

  private static func start(_ entry: inout Followed, _ status: StatusV1) -> Result? {
    // An earlier status is the stopped bot's last one.
    guard status.writtenAt.date >= entry.requestedAt else { return nil }
    switch status.botState {
    case .running: return .done
    case .starting:
      entry.step = .recovering
      return nil
    case .stopping, .stopped:
      return entry.step == .recovering ? .refused(String(localized: CommandCardText.stoppedAgain)) : nil
    case .other: return nil
    }
  }

  private static func follow(
    _ command: OperatorCommand, _ entry: inout Followed, _ status: StatusV1, stale: Bool
  ) -> Result? {
    let record = status.recentCommands.first { $0.commandId == entry.id }
    if let record, record.outcome == .refused {
      return .refused(record.causeText ?? String(localized: CommandCardText.noCause))
    }
    switch command {
    case .stopBot, .stopBotMode:
      if record != nil || status.stopProgress?.commandId == entry.id { entry.step = .finishing }
      guard entry.step == .finishing else { return nil }
      if status.botState == .stopped { return .done }
      // It went silent before it said "stopped": the status line says so.
      return stale ? .gone : nil
    case .flatten, .emergency: return sold(&entry, status, record, symbol: nil)
    case .flattenSymbol(let symbol): return sold(&entry, status, record, symbol: symbol)
    case .entryStop, .soldByHand, .cancelOwnOrders, .cancelEntry, .chooseAccount:
      return record == nil ? nil : .done
    }
  }

  /// A close of `symbol` (nil: of everything): done once the position is gone.
  private static func sold(
    _ entry: inout Followed, _ status: StatusV1, _ record: CommandRecord?, symbol: String?
  ) -> Result? {
    if record != nil && entry.step == .waiting {
      entry.step = .selling
      entry.movedAt = status.writtenAt.date
    }
    guard entry.step == .selling else { return nil }
    guard status.positions.contains(where: { symbol == nil || $0.symbol == symbol }) else { return .done }
    let working = status.closes.contains { symbol == nil || $0.symbol == symbol }
    let later = entry.movedAt.map { status.writtenAt.date > $0 } ?? true
    return working || !later ? nil : .gone
  }

  /// Why the checks stopped the start.
  static func cause(_ check: MorningCheckV1) -> String {
    let failed = String(localized: SystemText.check(check.failedCheck?.name ?? ""))
    return switch check.outcome {
    case .noSession: String(localized: SystemText.noSession)
    case .configInvalid: String(localized: SystemText.configInvalid)
    case .failed, .ready: String(localized: SystemText.checkFailed(failed))
    }
  }
}

extension CommandPress {
  /// The card's title while the command is on its way.
  public var busyTitle: LocalizedStringResource {
    switch self {
    case .start: InFlightText.startBot
    // Close all is the emergency command: its pause and cancel are quick, the closing is what shows.
    case .command(.emergency): OperatorCommand.flatten.inFlightTitle
    case .command(let command): command.inFlightTitle
    }
  }

  /// The line under the card that the command was not carried out, with its cause.
  public func note(_ cause: String) -> LocalizedStringResource {
    switch self {
    case .start: CommandCardText.notStarted(cause)
    case .command(.stopBot), .command(.stopBotMode): CommandCardText.notStopped(cause)
    case .command(.entryStop(on: true)): CommandCardText.notPaused(cause)
    case .command(.entryStop(on: false)): CommandCardText.notResumed(cause)
    case .command(.flatten), .command(.flattenSymbol), .command(.emergency), .command(.soldByHand):
      CommandCardText.notClosed(cause)
    case .command(.cancelOwnOrders), .command(.cancelEntry), .command(.chooseAccount): CommandCardText.notDone(cause)
    }
  }
}

extension CommandFollow.Step {
  /// The card's line while the command stands here.
  public var line: LocalizedStringResource {
    switch self {
    case .waiting: ButtonText.waiting
    case .selling: CommandCardText.selling
    case .finishing: CommandCardText.finishing
    case .checking: CommandCardText.checking
    case .recovering: CommandCardText.recovering
    }
  }
}
