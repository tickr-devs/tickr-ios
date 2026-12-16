import Foundation

// Swift mirror of src/tickr/api/contract.py, version 1. JSON keys are spelled out in
// CodingKeys so a rename on either side fails the fixture tests instead of decoding silently.

public enum BotState: String, FallbackDecodable, Codable, Sendable {
  case starting, running, stopping, stopped, other

  /// A value newer than the app reads as `other`.
  public static let fallback = Self.other
}

/// A position's stop: verified working at the broker, sent and not confirmed, missing, not
/// known, or watched by the bot itself (outside the regular session, where the broker takes no
/// stop that acts).
public enum StopState: String, FallbackDecodable, Codable, Sendable {
  case verified, pending, missing, unknown, watched

  /// A value newer than the app reads as `unknown`.
  public static let fallback = Self.unknown
}

public enum StreamHealth: String, FallbackDecodable, Codable, Sendable {
  case fresh, quiet, lost, off

  /// A value newer than the app reads as `lost`.
  public static let fallback = Self.lost
}

/// A command's kind. A kind from a newer bot reads as `other`, so one unknown command never fails
/// a whole status or command list.
public enum CommandKind: String, Codable, Sendable, CaseIterable {
  case entryStopOn = "entry-stop-on"
  case entryStopOff = "entry-stop-off"
  case cancelOwnOrders = "cancel-own-orders"
  case flatten
  case stopBot = "stop-bot"
  case emergency
  /// Live trading turned on (by Face ID or Touch ID) or off for the real-money broker key.
  case liveOn = "live-on"
  case liveOff = "live-off"
  /// The owner sold a position by hand in the broker's app; the bot closes its trade from the
  /// broker's fills, or refuses and says why.
  case soldByHand = "sold-by-hand"
  /// The operator chose the broker account the bot trades (broker-accounts-v1); the bot restarts on it.
  case chooseAccount = "choose-account"
  /// A kind this app does not know.
  case other

  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = Self(rawValue: raw) ?? .other
  }
}

public enum CommandOutcome: String, FallbackDecodable, Codable, Sendable {
  case done, refused

  /// A value newer than the app reads as `refused`.
  public static let fallback = Self.refused
}

public struct EntryBlock: Codable, Hashable, Sendable {
  public let cause: String
  public let text: String
  /// False for an ordinary state that passes on its own (a position is already open, the time
  /// is outside the entry window): show it calmly, not as a warning.
  public let attention: Bool
  /// The values `text` names, by name (docs/api.md, "Reason codes"); empty when it names none.
  public let params: [String: String]

  enum CodingKeys: String, CodingKey {
    case cause
    case text
    case attention
    case params
  }

  public init(cause: String, text: String, attention: Bool, params: [String: String] = [:]) {
    self.cause = cause
    self.text = text
    self.attention = attention
    self.params = params
  }

  /// `attention` was added after version 1 shipped: a block written by an older bot has no
  /// such key and was always a warning.
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    cause = try c.decode(String.self, forKey: .cause)
    text = try c.decode(String.self, forKey: .text)
    attention = try c.decodeIfPresent(Bool.self, forKey: .attention) ?? true
    // Added after version 1 shipped, like `attention`.
    params = try c.decodeIfPresent([String: String].self, forKey: .params) ?? [:]
  }
}

public struct Freshness: Codable, Hashable, Sendable {
  public let lastBrokerReadAt: WireTime?
  public let lastQuoteAt: WireTime?
  public let stream: StreamHealth

  enum CodingKeys: String, CodingKey {
    case stream
    case lastBrokerReadAt = "last_broker_read_at"
    case lastQuoteAt = "last_quote_at"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    lastBrokerReadAt = try c.decodeNullable(WireTime.self, forKey: .lastBrokerReadAt)
    lastQuoteAt = try c.decodeNullable(WireTime.self, forKey: .lastQuoteAt)
    stream = try c.decode(StreamHealth.self, forKey: .stream)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encodeNullable(lastBrokerReadAt, forKey: .lastBrokerReadAt)
    try c.encodeNullable(lastQuoteAt, forKey: .lastQuoteAt)
    try c.encode(stream, forKey: .stream)
  }
}

public struct CommandRecord: Codable, Hashable, Sendable {
  public let commandId: String
  public let kind: CommandKind
  public let requestedAt: WireTime
  public let processedAt: WireTime
  public let outcome: CommandOutcome
  public let cause: String?
  /// The codes of `cause` (added after version 1 shipped: empty from an older API).
  public let causeCodes: [ReasonV1]

  enum CodingKeys: String, CodingKey {
    case kind, outcome, cause
    case commandId = "command_id"
    case requestedAt = "requested_at"
    case processedAt = "processed_at"
    case causeCodes = "cause_codes"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    commandId = try c.decode(String.self, forKey: .commandId)
    kind = try c.decode(CommandKind.self, forKey: .kind)
    requestedAt = try c.decode(WireTime.self, forKey: .requestedAt)
    processedAt = try c.decode(WireTime.self, forKey: .processedAt)
    outcome = try c.decode(CommandOutcome.self, forKey: .outcome)
    cause = try c.decodeNullable(String.self, forKey: .cause)
    causeCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .causeCodes) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(commandId, forKey: .commandId)
    try c.encode(kind, forKey: .kind)
    try c.encode(requestedAt, forKey: .requestedAt)
    try c.encode(processedAt, forKey: .processedAt)
    try c.encode(outcome, forKey: .outcome)
    try c.encodeNullable(cause, forKey: .cause)
    try c.encode(causeCodes, forKey: .causeCodes)
  }

  /// What the command did or why it was refused, in the person's language (the bot's words for an unknown code).
  public var causeText: String? { ApiText.prose(causeCodes, text: cause) }
}

/// What the bot writes to its status file; served inside StatusResponseV1.
public struct StatusV1: Codable, Hashable, Sendable {
  public let writtenAt: WireTime
  public let botState: BotState
  public let runId: String?
  public let environment: String
  public let tradingGate: Gate
  public let strategy: StrategyId
  public let entryStop: Bool
  public let entryBlock: EntryBlock?
  public let fences: [Fence]
  public internal(set) var position: Position?
  public let tradesToday: [Trade]
  public let resultTodayGrossUsd: DecimalString
  public let freshness: Freshness
  public let recentCommands: [CommandRecord]
  /// Realized loss counted against the daily limit; nil when the bot cannot compute it.
  public let realizedLossTodayUsd: DecimalString?
  /// Worst-case loss reserved by entries in flight; nil when unknown.
  public let openReservationsUsd: DecimalString?
  /// What is left of the daily loss limit after losses and reservations; nil when unknown.
  public let dailyRoomUsd: DecimalString?
  /// Every open position; `position` is the first of them, kept for older readers.
  public internal(set) var positions: [Position]
  /// The code version the running bot's run records; nil when not recorded. See `CodeVersion`.
  public let codeVersion: String?
  /// Today's broker fees, the result after them, and the broker's own realized result (docs/api.md); nil while unknown.
  public let feesTodayUsd: DecimalString?
  public let resultTodayNetUsd: DecimalString?
  public let resultTodayBrokerUsd: DecimalString?
  /// This New York week's net realized loss after fees, as the weekly loss limit counts it; nil when
  /// unknown or from an older bot. Only the API's answer carries it, from the bot's run facts file.
  public let realizedLossWeekUsd: DecimalString?
  /// Stop-outs in a row today, as the stop-out streak lock counts them; nil from an older bot.
  public let stopOutStreak: Int?
  /// The loss lock keys were in the decoded document (the API's answer; status.json has none).
  private let lossLocksShown: Bool
  /// The broker this run trades with, as its texts name it; nil from an older bot or without the run facts.
  /// Only the API's answer carries it, from the bot's run facts file.
  public let brokerName: String?
  /// `broker_name` was in the decoded document (the API's answer; status.json has none).
  private let brokerNameShown: Bool
  /// Every live protection setting with the value new entries are admitted under now; empty from an older bot.
  /// Only the API's answer carries it, from the bot's run facts file; status.json has none (docs/api.md, "Run facts").
  public var protectionInForce: [ProtectionValue] { protectionInForceShown ?? [] }
  private let protectionInForceShown: [ProtectionValue]?
  /// The stop-bot this run obeyed or is carrying out; nil while none (and from an older bot).
  public let stopProgress: StopProgress?
  /// Every own entry working at the broker with nothing filled yet; empty from an older bot.
  public let workingEntries: [WorkingEntry]
  /// Every position whose close is under way or stuck; empty while none is, and from an older bot.
  /// Only the API's answer carries it, read from the bot's database; status.json has none.
  public var closes: [PositionCloseV1] { closesShown ?? [] }
  private let closesShown: [PositionCloseV1]?
  /// Every position the broker disagrees on (API answer only, like `closes`); empty while none is.
  public var mismatches: [PositionMismatchV1] { mismatchesShown ?? [] }
  private let mismatchesShown: [PositionMismatchV1]?
  public let schemaVersion: Int
  /// Who decides this run's entries (docs/api.md, "Decider"); nil from an older API.
  public let decider: DeciderV1?

  enum CodingKeys: String, CodingKey {
    case environment, strategy, fences, position, freshness, positions, decider, closes, mismatches
    case codeVersion = "code_version"
    case writtenAt = "written_at"
    case botState = "bot_state"
    case runId = "run_id"
    case tradingGate = "trading_gate"
    case entryStop = "entry_stop"
    case entryBlock = "entry_block"
    case tradesToday = "trades_today"
    case resultTodayGrossUsd = "result_today_gross_usd"
    case recentCommands = "recent_commands"
    case realizedLossTodayUsd = "realized_loss_today_usd"
    case openReservationsUsd = "open_reservations_usd"
    case dailyRoomUsd = "daily_room_usd"
    case feesTodayUsd = "fees_today_usd"
    case resultTodayNetUsd = "result_today_net_usd"
    case resultTodayBrokerUsd = "result_today_broker_usd"
    case realizedLossWeekUsd = "realized_loss_week_usd"
    case stopOutStreak = "stop_out_streak"
    case brokerName = "broker_name"
    case protectionInForce = "protection_in_force"
    case stopProgress = "stop_progress"
    case workingEntries = "working_entries"
    case schemaVersion = "schema_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    schemaVersion = try c.decodeVersion(forKey: .schemaVersion, expected: Wire.statusSchemaVersion)
    writtenAt = try c.decode(WireTime.self, forKey: .writtenAt)
    botState = try c.decode(BotState.self, forKey: .botState)
    runId = try c.decodeNullable(String.self, forKey: .runId)
    environment = try c.decode(String.self, forKey: .environment)
    tradingGate = try c.decode(Gate.self, forKey: .tradingGate)
    strategy = try c.decode(StrategyId.self, forKey: .strategy)
    entryStop = try c.decode(Bool.self, forKey: .entryStop)
    entryBlock = try c.decodeNullable(EntryBlock.self, forKey: .entryBlock)
    fences = try c.decode([Fence].self, forKey: .fences)
    position = try c.decodeNullable(Position.self, forKey: .position)
    tradesToday = try c.decode([Trade].self, forKey: .tradesToday)
    resultTodayGrossUsd = try c.decode(DecimalString.self, forKey: .resultTodayGrossUsd)
    freshness = try c.decode(Freshness.self, forKey: .freshness)
    recentCommands = try c.decode([CommandRecord].self, forKey: .recentCommands)
    realizedLossTodayUsd = try c.decodeNullable(DecimalString.self, forKey: .realizedLossTodayUsd)
    openReservationsUsd = try c.decodeNullable(DecimalString.self, forKey: .openReservationsUsd)
    dailyRoomUsd = try c.decodeNullable(DecimalString.self, forKey: .dailyRoomUsd)
    positions = try c.decode([Position].self, forKey: .positions)
    // Added after version 1 shipped: an older bot's status has none of these keys.
    codeVersion = try c.decodeIfPresent(String.self, forKey: .codeVersion)
    feesTodayUsd = try c.decodeIfPresent(DecimalString.self, forKey: .feesTodayUsd)
    resultTodayNetUsd = try c.decodeIfPresent(DecimalString.self, forKey: .resultTodayNetUsd)
    resultTodayBrokerUsd = try c.decodeIfPresent(DecimalString.self, forKey: .resultTodayBrokerUsd)
    lossLocksShown = c.contains(.realizedLossWeekUsd)
    realizedLossWeekUsd = try c.decodeIfPresent(DecimalString.self, forKey: .realizedLossWeekUsd)
    stopOutStreak = try c.decodeIfPresent(Int.self, forKey: .stopOutStreak)
    brokerNameShown = c.contains(.brokerName)
    brokerName = try c.decodeIfPresent(String.self, forKey: .brokerName)
    protectionInForceShown = try c.decodeIfPresent([ProtectionValue].self, forKey: .protectionInForce)
    stopProgress = try c.decodeIfPresent(StopProgress.self, forKey: .stopProgress)
    workingEntries = try c.decodeIfPresent([WorkingEntry].self, forKey: .workingEntries) ?? []
    closesShown = try c.decodeIfPresent([PositionCloseV1].self, forKey: .closes)
    mismatchesShown = try c.decodeIfPresent([PositionMismatchV1].self, forKey: .mismatches)
    decider = try c.decodeIfPresent(DeciderV1.self, forKey: .decider)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(schemaVersion, forKey: .schemaVersion)
    try c.encode(writtenAt, forKey: .writtenAt)
    try c.encode(botState, forKey: .botState)
    try c.encodeNullable(runId, forKey: .runId)
    try c.encode(environment, forKey: .environment)
    try c.encode(tradingGate, forKey: .tradingGate)
    try c.encode(strategy, forKey: .strategy)
    try c.encode(entryStop, forKey: .entryStop)
    try c.encodeNullable(entryBlock, forKey: .entryBlock)
    try c.encode(fences, forKey: .fences)
    try c.encodeNullable(position, forKey: .position)
    try c.encode(tradesToday, forKey: .tradesToday)
    try c.encode(resultTodayGrossUsd, forKey: .resultTodayGrossUsd)
    try c.encode(freshness, forKey: .freshness)
    try c.encode(recentCommands, forKey: .recentCommands)
    try c.encodeNullable(realizedLossTodayUsd, forKey: .realizedLossTodayUsd)
    try c.encodeNullable(openReservationsUsd, forKey: .openReservationsUsd)
    try c.encodeNullable(dailyRoomUsd, forKey: .dailyRoomUsd)
    try c.encode(positions, forKey: .positions)
    try c.encodeNullable(codeVersion, forKey: .codeVersion)
    try c.encodeNullable(feesTodayUsd, forKey: .feesTodayUsd)
    try c.encodeNullable(resultTodayNetUsd, forKey: .resultTodayNetUsd)
    try c.encodeNullable(resultTodayBrokerUsd, forKey: .resultTodayBrokerUsd)
    if lossLocksShown {
      try c.encodeNullable(realizedLossWeekUsd, forKey: .realizedLossWeekUsd)
      try c.encodeNullable(stopOutStreak, forKey: .stopOutStreak)
    }
    if brokerNameShown {
      try c.encodeNullable(brokerName, forKey: .brokerName)
    }
    try c.encodeIfPresent(protectionInForceShown, forKey: .protectionInForce)
    try c.encodeNullable(stopProgress, forKey: .stopProgress)
    try c.encode(workingEntries, forKey: .workingEntries)
    try c.encodeIfPresent(closesShown, forKey: .closes)
    try c.encodeIfPresent(mismatchesShown, forKey: .mismatches)
    // Only the API's answer carries `decider`; the bot's status file has none (docs/api.md, "Decider").
    try c.encodeIfPresent(decider, forKey: .decider)
  }
}

/// POST /pair on the remote port: the bearer token a pairing code bought, answered once.
public struct PairedV1: Codable, Hashable, Sendable {
  public let token: String
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case token
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    token = try c.decode(String.self, forKey: .token)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(apiVersion, forKey: .apiVersion)
    try c.encode(token, forKey: .token)
  }
}

/// POST /commands/*: queued for the bot, not yet executed.
public struct CommandAcceptedV1: Codable, Hashable, Sendable {
  public let command: CommandV1
  public let warning: String?
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case command, warning
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    command = try c.decode(CommandV1.self, forKey: .command)
    warning = try c.decodeNullable(String.self, forKey: .warning)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(apiVersion, forKey: .apiVersion)
    try c.encode(command, forKey: .command)
    try c.encodeNullable(warning, forKey: .warning)
  }
}

/// GET /commands/pending.
public struct PendingCommandsV1: Codable, Hashable, Sendable {
  public let commands: [CommandV1]
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case commands
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    commands = try c.decode([CommandV1].self, forKey: .commands)
  }
}
