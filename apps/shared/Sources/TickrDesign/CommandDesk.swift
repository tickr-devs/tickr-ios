import Observation
import SwiftUI
import TickrKit

/// What the action cards show of the commands sent from this app: on its way (`CommandFollow`),
/// done for a moment once the bot said so, or not carried out, with the cause in the card until
/// the next press. One per app run (`Container.commandDesk`): on iPad both layouts' models feed and
/// show the same one.
@MainActor
@Observable
public final class CommandDesk {
  private var follow = CommandFollow()
  /// The press whose card shows done, for `Tokens.Hold.doneSeconds`.
  public private(set) var done: CommandPress?
  /// The press whose owner is being asked (Face ID, Touch ID or the passcode): nothing is sent yet.
  public var asking: CommandPress?
  /// Why a press was not carried out, in the person's language, by press.
  private var notes: [CommandPress: String] = [:]
  /// The note the last press took away: its room stays in the card until that press ended, so
  /// the card below does not move up under the finger.
  private var room: (press: CommandPress, text: String)?
  /// A close ended without a sale: the screen settles, and Close all rests meanwhile.
  private var closeEnded = false
  @ObservationIgnored private var settle: Task<Void, Never>?
  /// How many views show each press's card where a person can see it: what they tell needs no notice.
  @ObservationIgnored private var shown: [CommandPress: Int] = [:]
  /// Commands whose outcome their card tells, by id.
  @ObservationIgnored private var told: Set<String> = []
  /// Commands sent from this app whose outcome no status told yet, by id. Here, not in a model:
  /// a Duo folded or an iPad window resized meanwhile reads on with the other layout's model.
  @ObservationIgnored private var awaited: [String: (command: OperatorCommand, title: String)] = [:]
  /// The trade behind each symbol's close card (`tradeID(_:)`).
  @ObservationIgnored var trades = OpenTrades()
  /// The bot these commands went to (`use(_:)`); nil until the first read.
  @ObservationIgnored private var server: URL?
  @ObservationIgnored private var doneClear: Task<Void, Never>?

  nonisolated public init() {}

  // MARK: what the cards show

  /// The phase of a press's card; `sending` while its send has no answer yet.
  public func phase(_ press: CommandPress, sending: Bool) -> ActionCard.Phase {
    if sending || asking == press || follow.step(press) != nil { return .loading }
    return done == press ? .done : .ready
  }

  /// The line of a card on its way: what the bot does now, or that the owner is asked first.
  public func line(_ press: CommandPress) -> LocalizedStringResource {
    asking == press ? ButtonText.confirming : follow.step(press)?.line ?? ButtonText.waiting
  }

  /// Start's card: followed from this app, or starting by the bot's own status (its schedule, or
  /// another device).
  public func start(sending: Bool, _ response: StatusResponseV1?) -> (phase: ActionCard.Phase, line: LocalizedStringResource) {
    let phase = phase(.start, sending: sending)
    guard phase == .ready, Self.state(response) == .starting else { return (phase, line(.start)) }
    return (.loading, CommandFollow.Step.recovering.line)
  }

  /// Stop's card, in whichever mode it was sent (`press`), or stopping by the bot's own status.
  public func stop(sending: OperatorCommand?, _ response: StatusResponseV1?)
    -> (press: CommandPress, phase: ActionCard.Phase, line: LocalizedStringResource) {
    let sent = sending.flatMap { $0.kind == .stopBot ? CommandPress.command($0) : nil }
    let press = sent ?? stopPressed ?? .command(.stopBot)
    let phase = phase(press, sending: sent != nil)
    guard phase == .ready, Self.state(response) == .stopping else { return (press, phase, line(press)) }
    return (press, .loading, CommandFollow.Step.finishing.line)
  }

  /// The close card of the position on screen. It keeps its place from the press until the position
  /// is sold: if it left earlier, the next close card would slide under the finger that repeats the
  /// hold, and sell something else.
  public struct CloseCard: Equatable {
    /// The position the card names: the one on screen, or the one just sold while its done shows.
    public let symbol: String
    public let phase: ActionCard.Phase
    public let line: LocalizedStringResource
    /// The close is stuck (its steps say why) or Close all already covers it: a second close would
    /// only be refused, or sell twice.
    public let rests: Bool
  }

  /// The close card of `symbol`: followed from this app, or being closed by the bot's own status
  /// (its stop, Close all, or another device).
  public func close(of symbol: String, sending: OperatorCommand?, _ response: StatusResponseV1?) -> CloseCard {
    if let sold = justSold, sold != symbol, response?.status?.positions.contains(where: { $0.symbol == sold }) != true {
      return CloseCard(symbol: sold, phase: .done, line: CommandCardText.closeDoneLine, rests: false)
    }
    let press = CommandPress.command(.flattenSymbol(symbol))
    let close = response?.status?.close(of: symbol)
    if let close, close.step.stuck { return CloseCard(symbol: symbol, phase: .ready, line: line(press), rests: true) }
    let phase = phase(press, sending: sending == .flattenSymbol(symbol))
    guard phase == .ready, close != nil else {
      let all = self.phase(.command(.emergency), sending: sending == .emergency)
      let line = follow.step(press) == .selling ? sellingLine(symbol, response) : line(press)
      return CloseCard(symbol: symbol, phase: phase, line: line, rests: all == .loading)
    }
    return CloseCard(symbol: symbol, phase: .loading, line: sellingLine(symbol, response), rests: false)
  }

  /// What a close the bot took does now: the broker stop comes off before anything is sold. A stop
  /// the bot watches itself is not at the broker, so nothing has to come off first.
  private func sellingLine(_ symbol: String, _ response: StatusResponseV1?) -> LocalizedStringResource {
    let status = response?.status
    let watched = status?.positions.first { $0.symbol == symbol }?.stop.state == .watched
    let stopFirst = status?.close(of: symbol)?.step == .cancellingStop && !watched
    return stopFirst ? CommandCardText.stopFirst : CommandCardText.selling
  }

  /// Whether Close all rests: every open position is already being closed, by the bot's own status
  /// or by a close sent from this app. It also rests while the screen around it moves, which can
  /// bring it under the finger that repeats the hold: while this app's close of any position
  /// runs, and for a moment after it ended. A stuck close no longer holds it back: Close all may be
  /// what the person needs then.
  public func closeAllRests(sending: OperatorCommand?, _ response: StatusResponseV1?) -> Bool {
    guard let status = response?.status else { return false }
    if justSold != nil || closeEnded { return true }
    let working = status.positions.filter { status.close(of: $0.symbol)?.step.stuck != true }
      .map { OperatorCommand.flattenSymbol($0.symbol) }
    if working.contains(where: { sending == $0 || follow.step(.command($0)) != nil }) { return true }
    return status.positions.allSatisfy { position in
      let close = OperatorCommand.flattenSymbol(position.symbol)
      return status.isClosing(position.symbol) || phase(.command(close), sending: sending == close) == .loading
    }
  }

  /// Why Close all rests; nil for the moment the screen settles after a close that sold nothing.
  public func closeAllRest(sending: OperatorCommand?, _ response: StatusResponseV1?) -> CommandRest? {
    if let justSold { return .waits(justSold) }
    guard !closeEnded, let positions = response?.status?.positions else { return nil }
    let closing = positions.first { position in
      let close = OperatorCommand.flattenSymbol(position.symbol)
      return sending == close || follow.step(.command(close)) != nil
    }
    return closing.map { .waits($0.symbol) } ?? .closing
  }

  /// The position whose close shows done.
  private var justSold: String? {
    guard case .command(.flattenSymbol(let symbol)) = done else { return nil }
    return symbol
  }

  /// Which of the bot's cards a screen shows, so none ever stands there dead: Start of a bot that
  /// can be started, Pause (or Resume) with Stop of one that runs, Stop alone while it stops.
  public enum Cards: Equatable, Sendable {
    case start, entriesAndStop, stop, none

    /// The presses of these cards: `entries` is Pause or Resume, `stop` Stop's (`stop(sending:_:)`).
    public func presses(entries: OperatorCommand, stop: CommandPress) -> [CommandPress] {
      switch self {
      case .start: [.start]
      case .entriesAndStop: [.command(entries), stop]
      case .stop: [stop]
      case .none: []
      }
    }
  }

  public func cards(_ response: StatusResponseV1?, sending: OperatorCommand?, starting: Bool, canStart: Bool) -> Cards {
    let running = response?.status?.botState == .running
    if start(sending: starting, response).phase != .ready { return .start }
    if stop(sending: sending, response).phase != .ready { return running ? .entriesAndStop : .stop }
    if canStart { return .start }
    return running ? .entriesAndStop : .none
  }

  /// The bot's state by a current status; nil when it proves nothing.
  private static func state(_ response: StatusResponseV1?) -> BotState? {
    response?.stale == false ? response?.status?.botState : nil
  }

  /// The bot's commands a place offers together: Start, Pause or Resume, and Stop in each mode.
  private static let botPresses: [CommandPress] = [.start] + [
    OperatorCommand.entryStop(on: true), .entryStop(on: false), .stopBot, .stopBotMode(.leaveOpen), .stopBotMode(.closeAndStop),
  ].map(CommandPress.command)

  /// Why the bot's commands other than `shown` were not carried out: what went wrong can take a
  /// press's own card off the screen (a stale status, a read that failed).
  public func notes(besides shown: [CommandPress]) -> [String] {
    Self.botPresses.filter { !shown.contains($0) }.compactMap { notes[$0] }
  }

  /// "Not closed: …" under the press's card; nil when nothing went wrong.
  public func note(_ press: CommandPress) -> String? { notes[press] }

  /// The stop on its way, whichever mode it was sent with, or the one just done or not carried out.
  private var stopPressed: CommandPress? {
    let modes: [OperatorCommand] = [.stopBot, .stopBotMode(.leaveOpen), .stopBotMode(.closeAndStop)]
    return modes.map(CommandPress.command).first { follow.step($0) != nil || done == $0 || notes[$0] != nil }
  }

  /// Whether anything is on its way.
  public var busy: Bool { follow.busy }

  /// Whether a start is still followed: the System card then says what its checks found.
  public var followsStart: Bool { follow.followsStart }

  /// Whether the card of `press` is in view (`FollowedCard`).
  public func shows(_ press: CommandPress) -> Bool { shown[press, default: 0] > 0 }

  /// Whether the close card of any position is on screen.
  private var showsClose: Bool {
    shown.contains { press, views in
      guard case .command(.flattenSymbol) = press else { return false }
      return views > 0
    }
  }

  /// Whether the outcome of the command `id` is told by its card on screen.
  public func tells(_ id: String) -> Bool { told.contains(id) || follow.press(id).map(shows) == true }

  func appeared(_ press: CommandPress) { shown[press, default: 0] += 1 }
  func disappeared(_ press: CommandPress) { shown[press] = max(shown[press, default: 0] - 1, 0) }

  // MARK: what the models report

  /// A new press: what an earlier one could not do is no longer the news.
  public func pressed(_ press: CommandPress) {
    room = notes[press].map { (press, $0) }
    notes = [:]
  }

  private func leaveRoom(_ press: CommandPress) {
    if room?.press == press { room = nil }
  }

  /// The words whose room is kept in the card of `press` (`room`).
  func keptNote(_ press: CommandPress) -> String? { room?.press == press ? room?.text : nil }

  /// The API queued `command`; `maxAge` is the bot's command age limit (`CommandFollow.queued`).
  /// `shown` is the status on screen when a lost answer is found again (its receipt): the bot may
  /// have taken the command by then, and that is the news. True when it says so.
  @discardableResult
  public func queued(
    _ command: OperatorCommand, _ record: CommandV1, maxAge: Decimal?, shown: StatusResponseV1? = nil
  ) -> Bool {
    let press = CommandPress.command(command)
    notes[press] = nil
    guard CommandFollow.follows(command) else {
      finish(press)
      return false
    }
    clearDone()
    follow.queued(command, record, maxAge: maxAge)
    guard let shown, shown.status?.recentCommands.contains(where: { $0.commandId == record.commandId }) == true
    else { return false }
    read(shown)
    return true
  }

  /// The API passed Start on to the bot's host.
  public func started(_ answer: BotStartV1, maxAge: Decimal?) {
    notes[.start] = nil
    clearDone()
    follow.started(answer, maxAge: maxAge)
  }

  /// `press` was not sent, or its outcome is not known: `text` says so in full.
  public func failed(_ press: CommandPress, _ text: String) {
    notes[press] = text
    leaveRoom(press)
  }

  public func read(_ response: StatusResponseV1) {
    take(follow.read(response), response.status)
    guard !response.stale, let status = response.status else { return }
    trades.read(status)
    notes = notes.filter { !Self.holds($0.key, status) }
  }

  /// Whether the bot now is as `press` asked, whoever did it: "Not paused" over paused entries
  /// would contradict the screen.
  private static func holds(_ press: CommandPress, _ status: StatusV1) -> Bool {
    switch press {
    case .start: status.botState == .running
    case .command(.entryStop(on: true)): status.entryStop
    case .command(.entryStop(on: false)): status.entriesHold == nil
    case .command(.stopBot), .command(.stopBotMode): status.botState == .stopped
    default: false
    }
  }

  public func read(_ system: SystemV1) { take(follow.read(system)) }

  /// `command`, queued as `id` and sent as `title`, waits for its outcome (`outcomes(in:sold:)`).
  public func awaits(_ id: String, _ command: OperatorCommand, title: String) { awaited[id] = (command, title) }

  /// The outcomes in `status` that a notice has to say, each once, whichever model reads them first.
  /// A card on screen says its own, and a stop's record only says that the bot took it. A close's
  /// record says no more: it is done once its position is gone, unless a sale's own notice said so
  /// with this status (`sold`: the symbols of those notices).
  public func outcomes(in status: StatusV1?, sold: Set<String> = []) -> [(title: String, record: CommandRecord)] {
    guard let status else { return [] }
    return status.recentCommands.compactMap { record in
      let id = record.commandId
      guard let sent = awaited[id] else { return nil }
      let refused = record.outcome == .refused
      if !refused, sent.command.sells, follow.press(id) != nil { return nil }
      awaited[id] = nil
      guard !tells(id), refused || record.kind != .stopBot else { return nil }
      if !refused, sent.command.sells, sent.command.isSaid(bySalesOf: sold) || sent.command.leavesOpen(status) { return nil }
      return (sent.title, record)
    }
  }

  /// A model reads the bot at `server`. Another one forgets what was sent to the bot before; the
  /// same one keeps it, so the other layout's model that joins goes on with it (`CommandKeyStore.use`).
  public func use(_ server: URL?) {
    guard server != self.server else { return }
    self.server = server
    forget()
  }

  private func forget() {
    follow.forget()
    awaited = [:]
    notes = [:]
    room = nil
    told = []
    settle?.cancel()
    closeEnded = false
    clearDone()
  }

  private func take(_ ended: [CommandFollow.Ended], _ status: StatusV1? = nil) {
    for end in ended {
      if let id = end.id, tells(end, status) { told.insert(id) }
      leaveRoom(end.press)
      if end.result != .done, case .command(.flattenSymbol) = end.press { settleClose() }
      switch end.result {
      case .done:
        notes[end.press] = nil
        finish(end.press)
      case .refused(let cause): notes[end.press] = String(localized: end.press.note(cause))
      case .gone: break
      }
    }
  }

  /// Whether the card on screen tells how a command ended. Not one that ended without an answer (a
  /// record that comes later is still news), nor a refused close whose position is gone: its card
  /// goes with it.
  private func tells(_ end: CommandFollow.Ended, _ status: StatusV1?) -> Bool {
    // A sold position's done stands on the close card of the next one (`close(of:)`).
    if end.result == .done, case .command(.flattenSymbol) = end.press, showsClose { return true }
    guard shows(end.press) else { return false }
    switch (end.result, end.press) {
    case (.gone, _): return false
    case (.refused, .command(.flattenSymbol(let symbol))), (.refused, .command(.soldByHand(let symbol))):
      return status?.positions.contains { $0.symbol == symbol } ?? true
    case (.refused, .command(.emergency)), (.refused, .command(.flatten)): return status?.positions.isEmpty != true
    default: return true
    }
  }

  private func settleClose() {
    settle?.cancel()
    closeEnded = true
    settle = Task { [weak self] in
      try? await Task.sleep(for: .seconds(Tokens.Hold.doneSeconds))
      guard !Task.isCancelled else { return }
      self?.closeEnded = false
    }
  }

  func finish(_ press: CommandPress) {
    leaveRoom(press)
    doneClear?.cancel()
    done = press
    doneClear = Task { [weak self] in
      try? await Task.sleep(for: .seconds(Tokens.Hold.doneSeconds))
      guard !Task.isCancelled else { return }
      self?.done = nil
    }
  }

  private func clearDone() {
    doneClear?.cancel()
    done = nil
  }
}

extension Container {
  /// The commands on their way, for every card of both apps (`CommandDesk`). Tests get a fresh one
  /// under `@Suite(.container)`.
  @MainActor
  public var commandDesk: Factory<CommandDesk> {
    self { CommandDesk() }.cached
  }
}
