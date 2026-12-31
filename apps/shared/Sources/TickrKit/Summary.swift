import Foundation

/// How alarming the current state is; drives colours and the menu-bar symbol.
public enum Severity: Int, Comparable, Sendable {
  case ok = 0, attention = 1, alarm = 2

  public static func < (a: Severity, b: Severity) -> Bool { a.rawValue < b.rawValue }
}

/// The one line a person reads first, plus its severity. Pure, so iOS and tests share it.
public struct Headline: Equatable, Sendable {
  public let text: String
  public let severity: Severity
  /// The bot is off, about to start or starting by its schedule (`BotRun`): an expected silence,
  /// told calmly (blue, mockup v190, page p-off), never as a fault.
  public let calm: Bool
  /// What a pulse or transition beside the headline marks: a change of it is a real change of
  /// state. Not `text`: a stale status's text counts its age, which grows with every read of the
  /// same stale status.
  public let pulse: Pulse
  /// The start of the headline that names what has no stop: one position with its stop's state, two
  /// by their symbols, three or more as a count. `position` is the first to warn about.
  private static func withoutStop(_ status: StatusV1, least position: Position) -> LocalizedStringResource {
    let all = status.withoutStop
    guard let first = all.first, let last = all.last, first.symbol != last.symbol else {
      return L10n.headlineNoVerifiedStop(position.symbol, Board.stopStateTitle(position.stop.state))
    }
    return all.dropFirst().count == 1 ? L10n.headlineTwoWithoutStop(first.symbol, last.symbol)
      : L10n.headlineManyWithoutStop(all.count)
  }

  /// Whether the bot's entry block is the unprotected-position fence itself, which the headline's
  /// "has no verified stop" already says.
  static func blocksForThisFence(_ status: StatusV1) -> Bool {
    status.entryBlock.map { FenceKind(rawValue: $0.cause) == .unprotected } ?? false
  }

  /// The line after the headline about a trusted status: the open positions (`detail(_:)`), "stops
  /// verified" after the holding headline, or why entries are off; nil without a trusted status.
  public let detail: String?
  /// The headline already gives the bot's entry block, its cause or the same fence in other
  /// words: a screen does not say it a second time.
  public let saysEntryBlock: Bool
  /// The chosen broker account is missing and entries are stopped: a press on the headline opens
  /// Settings at the broker account card (board PBrokerAccount).
  public let choosesAccount: Bool
  /// The bot is stopped or silent and the headline says since when (`botDown`):
  /// its last status's age and gate are not said beside it.
  public let botDown: Bool

  /// The event key of `Headline.pulse`.
  public enum Pulse: Hashable, Sendable {
    /// The headline's words, which change only with the state they describe.
    case text(String)
    /// The status is stale, however old.
    case stale
  }

  /// `pulse` defaults to the text.
  public init(
    text: String, severity: Severity, calm: Bool = false, pulse: Pulse? = nil, detail: String? = nil,
    saysEntryBlock: Bool = false, choosesAccount: Bool = false, botDown: Bool = false
  ) {
    self.botDown = botDown
    self.saysEntryBlock = saysEntryBlock
    self.choosesAccount = choosesAccount
    self.text = text
    self.severity = severity
    self.calm = calm
    self.pulse = pulse ?? .text(text)
    self.detail = detail
  }

  /// `readFailed`: the last read of /status failed; it wins over an older good response. The
  /// headline says so in plain words; the failure's technical detail is the connection banner's
  /// (ConnectionState), behind its "Details".
  /// `run`: the bot's run by its schedule (`BotRun`) at `now`; off, starting or silent, it speaks
  /// for a status that did not come (nil keeps the stale status's alarm).
  public static func make(response: StatusResponseV1?, readFailed: Bool, run: BotRun? = nil, now: Date = .now)
    -> Headline {
    if readFailed {
      return Headline(text: String(localized: L10n.headlineNoConnection), severity: .alarm)
    }
    guard let response else {
      return Headline(text: String(localized: L10n.headlineConnecting), severity: .attention)
    }
    // Without a broker key the bot ends, and its schedule or silence would hide the reason: its last
    // status names it. A running bot's own alarms come first (below).
    if response.stale, let status = response.status, KeyRemoval.make(status.tradingGate) == .done {
      return keyRemoved(detail: nil)
    }
    if let run, let headline = run.headline(lastAnswer: response.status?.writtenAt.date, now: now) {
      return headline
    }
    guard let status = response.status, !response.silent else {
      let text = summary(response)
      return Headline(text: text, severity: .alarm, pulse: response.stale ? .stale : .text(text))
    }
    return alarm(status, response) ?? rest(status, response)
  }

  /// What a trusted status says before anything else: a position without a verified stop, one the
  /// bot is selling, a missing broker account, a broker key that is going or gone.
  private static func alarm(_ status: StatusV1, _ response: StatusResponseV1) -> Headline? {
<<<<<<< HEAD
=======
    // Its stop is unknown because of the close itself: the close is said, with what to do about it.
    let waiting = status.waitingCloses.map(\.symbol)
    if !waiting.isEmpty {
      let partSold = waiting.contains { status.close(of: $0)?.partSold == true }
      return Headline(text: String(localized: L10n.headlineCloseWaits(waiting)), severity: .attention,
        detail: String(localized: L10n.headlineCloseWaitsLine(partSold: partSold)))
    }
>>>>>>> origin/main
    if let position = status.leastCovered {
      // The bot's block is usually this same fence ("A position has no verified stop"): said once.
      // Without a block nothing follows: "Entries allowed" in an alarm would read as an all-clear.
      let saysMore = status.entryBlock != nil && !blocksForThisFence(status)
      let start = String(localized: withoutStop(status, least: position))
      return Headline(
        text: saysMore ? start + summary(response) : start.trimmingCharacters(in: .whitespaces),
        severity: status.awaitsItsStop(position) ? .attention : .alarm,
        detail: detail(status), saysEntryBlock: status.entryBlock != nil)
    }
    // The positions the bot is selling: their stops are off on purpose, so the closes are said,
    // amber; a stopped bot sells nothing.
    let closing = status.positions.map(\.symbol).filter(status.isClosing)
    if !closing.isEmpty, status.botState != .stopped {
      return Headline(text: String(localized: L10n.headlineClosing(closing)), severity: .attention,
        detail: detail(status))
    }
    // The chosen broker account is gone: no entry until the operator chooses one (board PBrokerAccount).
    if status.entryBlock.map({ FenceKind(rawValue: $0.cause) == .brokerAccount }) == true {
      return Headline(text: String(localized: L10n.headlineNoBrokerAccount), severity: .alarm,
        detail: String(localized: L10n.headlineChooseAccount), saysEntryBlock: true, choosesAccount: true)
    }
    switch KeyRemoval.make(status.tradingGate) {
    case .done: return keyRemoved(detail: detail(status))
    case .waiting:
      return Headline(text: String(localized: L10n.headlineRemovingKey), severity: .attention, detail: detail(status),
        saysEntryBlock: true)
    case nil: return nil
    }
  }

  /// What a trusted status says when `alarm` has nothing.
  private static func rest(_ status: StatusV1, _ response: StatusResponseV1) -> Headline {
    // Below an alarm (mockup v109): a block that needs the operator, then held positions, then a
    // trading gate closed in config, then the calm rest. The closed gate is a setting, not a fault:
    // it never warns, and its grey badge beside the headline says it even while positions are held.
    let gateClosed = status.entryBlock.map { BlockCode(rawValue: $0.cause) == .tradingGateClosed } ?? false
    if status.entryBlock?.attention == true, !gateClosed {
      return Headline(text: summary(response), severity: .attention, detail: detail(status),
        saysEntryBlock: true)
    }
    // Open positions, all protected and nothing for the operator to do: the headline says what
    // the bot holds, as on the design, not why a further entry would be refused.
    if !status.positions.isEmpty {
      let count = status.positions.count
      let text = count == 1 ? L10n.headlineHoldingOne : L10n.headlineHolding(count)
      // Every stop is protected here; one the bot watches itself is not called verified.
      let watched = status.positions.contains { $0.stop.state == .watched }
      let verified = count == 1 ? L10n.headlineStopVerified : L10n.headlineStopsVerified
      let detail = watched ? L10n.stateWatched : verified
      return Headline(text: String(localized: text), severity: .ok, detail: String(localized: detail))
    }
    if gateClosed {
      return Headline(text: String(localized: L10n.headlineEntriesOff), severity: .ok,
        detail: String(localized: L10n.headlineGateClosedInConfig))
    }
    // An ordinary refusal (outside the entry window) is calm.
    return Headline(text: summary(response), severity: .ok, detail: detail(status),
      saysEntryBlock: status.entryBlock != nil)
  }

  /// `detail`: nil beside an old status, whose positions and stops nobody watches now.
  private static func keyRemoved(detail: String?) -> Headline {
    Headline(text: String(localized: L10n.headlineNoBrokerKey), severity: .alarm, detail: detail,
      saysEntryBlock: true)
  }

  /// The line after the headline about a trusted status: how many positions are open and how
  /// many a verified broker stop protects, then how many own entry orders work (mockup v162); with
  /// none open, how many entry orders work, or that none is open.
  static func detail(_ status: StatusV1) -> String {
    let positions = Board.positions(status)
    guard !positions.isEmpty else {
      switch status.workingEntries.count {
      case 0: return String(localized: L10n.headlineNoOpenPosition)
      case 1: return String(localized: L10n.headlineEntryWorking)
      case let count: return String(localized: L10n.headlineEntriesWorking(count))
      }
    }
    let protected = positions.filter { $0.stop.state.isProtected }.count
    let entries = status.workingEntries.count
    guard entries > 0 else { return String(localized: L10n.headlineProtectedPositions(positions.count, protected)) }
    // With entries working the positions' part is the board's short one while every stop is
    // verified; otherwise it keeps saying how many are protected.
    let held = String(localized: protected < positions.count
      ? L10n.headlineProtectedPositions(positions.count, protected)
      : positions.count == 1 ? L10n.headlinePositionProtected : L10n.headlinePositionsProtected(positions.count))
    let working = String(localized: entries == 1 ? L10n.headlineEntryWorkingShort : L10n.headlineEntriesWorkingShort(entries))
    return String(localized: L10n.headlineWithEntries(held, working))
  }

  /// The bot's one-line summary in the person's language, built from the status as the bot builds
  /// its English `summary` (contract.summarize): the status's absence, its age, the entry block,
  /// or that entries are allowed.
  static func summary(_ response: StatusResponseV1) -> String {
    guard let status = response.status else {
      return String(localized: L10n.headlineUnavailable(response.unavailableCauseText ?? response.summary))
    }
    if response.silent {
      let seconds = response.ageSeconds.map { NSDecimalNumber(decimal: $0.value).intValue }
      return seconds.map { String(localized: L10n.headlineStale(Elapsed.text(seconds: $0))) } ?? response.summary
    }
    if let block = status.entryBlock { return ApiText.entryBlock(block) }
    return String(localized: L10n.headlineAllowed)
  }
}

extension Headline {
  /// The headline under the banner of a silent bot's positions (Mac and iPad Overview). The banner
  /// says that the bot is silent and what protects the positions, so the headline says only when
  /// the last status came, `ageSeconds` ago; any headline but the stale one stays as it is.
  public func belowSilentBanner(ageSeconds: DecimalString?) -> Headline {
    guard pulse == .stale, let ageSeconds else { return self }
    let age = Elapsed.text(seconds: NSDecimalNumber(decimal: ageSeconds.value).intValue)
    return Headline(text: String(localized: L10n.headlineLastStatus(age)), severity: severity, pulse: pulse)
  }
}
