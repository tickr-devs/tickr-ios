import Foundation

// Swift mirror of jobs-v1 (GET /jobs) in src/tickr/api/contract.py: what runs on its own on the
// Mac (the bot's reconcile loop, the database backup, the launchd jobs) and today's session times.

/// The bot's reconcile loop: how often it runs, when it last ran and, while the bot runs, next.
public struct ReconcileJobV1: Codable, Hashable, Sendable {
  public let intervalSeconds: DecimalString
  public let lastAt: WireTime?
  /// Set only while the bot runs.
  public let nextAt: WireTime?

  enum CodingKeys: String, CodingKey {
    case intervalSeconds = "interval_seconds"
    case lastAt = "last_at"
    case nextAt = "next_at"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    intervalSeconds = try c.decode(DecimalString.self, forKey: .intervalSeconds)
    lastAt = try c.decodeNullable(WireTime.self, forKey: .lastAt)
    nextAt = try c.decodeNullable(WireTime.self, forKey: .nextAt)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(intervalSeconds, forKey: .intervalSeconds)
    try c.encodeNullable(lastAt, forKey: .lastAt)
    try c.encodeNullable(nextAt, forKey: .nextAt)
  }

  /// The next run to count down to; nil once it passed, and while the bot is not `heard`: a time it once
  /// planned says nothing of a silent bot.
  public func upcoming(now: Date, heard: Bool) -> Date? {
    guard heard, let next = nextAt?.date, next > now else { return nil }
    return next
  }
}

/// The nightly fetch of market data for the Lab's replay: when it last finished, the last day it
/// holds and how many new sessions it added, or why it did not run or stopped.
public struct NightlyFetchJobV1: Codable, Hashable, Sendable {
  public let finishedAt: WireTime?
  public let lastDay: WireDate?
  public let newSessions: Int?
  public let cause: String?
  /// The codes of `cause` (added after version 1 shipped: empty from an older API).
  public let causeCodes: [ReasonV1]

  enum CodingKeys: String, CodingKey {
    case cause
    case finishedAt = "finished_at"
    case lastDay = "last_day"
    case newSessions = "new_sessions"
    case causeCodes = "cause_codes"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    finishedAt = try c.decodeNullable(WireTime.self, forKey: .finishedAt)
    lastDay = try c.decodeNullable(WireDate.self, forKey: .lastDay)
    newSessions = try c.decodeNullable(Int.self, forKey: .newSessions)
    cause = try c.decodeNullable(String.self, forKey: .cause)
    causeCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .causeCodes) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encodeNullable(finishedAt, forKey: .finishedAt)
    try c.encodeNullable(lastDay, forKey: .lastDay)
    try c.encodeNullable(newSessions, forKey: .newSessions)
    try c.encodeNullable(cause, forKey: .cause)
    try c.encode(causeCodes, forKey: .causeCodes)
  }

  /// Why the nightly fetch did not run or stopped, in the person's language (the bot's words for an unknown code).
  public var causeText: String? { ApiText.prose(causeCodes, text: cause) }
}

/// The database backup: the last good one, the last failure with its error, or why neither is known.
public struct BackupJobV1: Codable, Hashable, Sendable {
  public let lastAt: WireTime?
  public let lastFailedAt: WireTime?
  public let lastFailedError: String?
  public let cause: String?
  /// The codes of `cause` (added after version 1 shipped: empty from an older API).
  public let causeCodes: [ReasonV1]

  enum CodingKeys: String, CodingKey {
    case cause
    case lastAt = "last_at"
    case lastFailedAt = "last_failed_at"
    case lastFailedError = "last_failed_error"
    case causeCodes = "cause_codes"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    lastAt = try c.decodeNullable(WireTime.self, forKey: .lastAt)
    lastFailedAt = try c.decodeNullable(WireTime.self, forKey: .lastFailedAt)
    lastFailedError = try c.decodeNullable(String.self, forKey: .lastFailedError)
    cause = try c.decodeNullable(String.self, forKey: .cause)
    causeCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .causeCodes) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encodeNullable(lastAt, forKey: .lastAt)
    try c.encodeNullable(lastFailedAt, forKey: .lastFailedAt)
    try c.encodeNullable(lastFailedError, forKey: .lastFailedError)
    try c.encodeNullable(cause, forKey: .cause)
    try c.encode(causeCodes, forKey: .causeCodes)
  }

  /// Why no backup is known, in the person's language (the bot's words for an unknown code).
  public var causeText: String? { ApiText.prose(causeCodes, text: cause) }
}

/// A launchd job on the Mac: its name, its start time in the Mac's local time ("HH:MM") and the
/// weekdays it runs on, in launchd numbering as in the Python contract: 1 = Monday … 5 = Friday,
/// and both 0 and 7 mean Sunday.
public struct LaunchdJobV1: Codable, Hashable, Sendable {
  public let name: String
  public let localTime: String
  public let weekdays: [Int]

  enum CodingKeys: String, CodingKey {
    case name, weekdays
    case localTime = "local_time"
  }
}

/// Today's regular session in New York, from the exchange calendar, with its extended hours.
public struct SessionTimesV1: Codable, Hashable, Sendable {
  public let day: WireDate
  public let regularOpen: WireTime
  public let lastEntryAt: WireTime
  public let flattenAt: WireTime
  public let regularClose: WireTime
  /// The calendar's pre-market open and extended close, traded or not. Added after version 1
  /// shipped: nil from an older bot, whose extended hours are then unknown (docs/api.md).
  public let premarketOpen: WireTime?
  public let extendedClose: WireTime?
  /// The first entry of the day's first window the bot trades: before `regularOpen` when it trades
  /// the pre-market. Nil from an older bot, which does not say.
  public let firstEntryAt: WireTime?

  enum CodingKeys: String, CodingKey {
    case day
    case firstEntryAt = "first_entry_at"
    case regularOpen = "regular_open"
    case lastEntryAt = "last_entry_at"
    case flattenAt = "flatten_at"
    case regularClose = "regular_close"
    case premarketOpen = "premarket_open"
    case extendedClose = "extended_close"
  }
}

/// The next regular session that opens after the jobs' `served_at`, from the session calendar
/// (GET /jobs `next_session`): display only, for the headline's "Opens in" overnight and over
/// weekends and holidays.
public struct NextSessionV1: Codable, Hashable, Sendable {
  /// The calendar's kind of the day: a full regular session or a half day (an early close).
  public enum Kind: String, FallbackDecodable, Codable, Hashable, Sendable {
    case regular
    case halfDay = "half_day"

    /// A kind newer than the app reads as `regular`; the session's times are the bot's own.
    public static let fallback = Self.regular
  }

  public let day: WireDate
  public let regularOpen: WireTime
  public let regularClose: WireTime
  public let kind: Kind

  enum CodingKeys: String, CodingKey {
    case day, kind
    case regularOpen = "regular_open"
    case regularClose = "regular_close"
  }
}

/// The next edge of the bot's trading day after the jobs' `served_at` (GET /jobs
/// `day_boundary`): the end of the day it is in, or the start of the next day it trades. Display
/// only, for the headline's countdown: the apps count to `at` and name `kind`, deciding nothing
/// by the clock.
public struct DayBoundaryV1: Codable, Hashable, Sendable {
  public enum Kind: String, KnownDecodable, Codable, Hashable, Sendable {
    case opens, closes
  }

  public let kind: Kind
  public let at: WireTime
}

/// GET /jobs.
public struct JobsV1: Codable, Hashable, Sendable {
  public let servedAt: WireTime
  public let botState: BotState?
  public let statusStale: Bool
  public let botStartedAt: WireTime?
  public let reconcile: ReconcileJobV1
  public let backup: BackupJobV1
  public let launchd: [LaunchdJobV1]
  /// Nil with `sessionCause` on a day with no session (a weekend, a holiday).
  public let session: SessionTimesV1?
  public let sessionCause: String?
  /// The codes of `sessionCause` (added after version 1 shipped: empty from an older API).
  public let sessionCauseCodes: [ReasonV1]
  /// The nightly market-data fetch for the Lab's replay.
  public let nightlyFetch: NightlyFetchJobV1
  /// The next regular session after `servedAt`; nil with `nextSessionCause` when the calendar
  /// cannot answer. Added after version 1 shipped: nil, with no cause, from an older API.
  public let nextSession: NextSessionV1?
  public let nextSessionCause: String?
  /// The codes of `nextSessionCause` (empty from an older API).
  public let nextSessionCauseCodes: [ReasonV1]
  /// The next start or end of the bot's trading day; nil with `dayBoundaryCause` when the
  /// calendar cannot answer. Added after version 1 shipped: nil, with no cause, from an older API.
  public let dayBoundary: DayBoundaryV1?
  public let dayBoundaryCause: String?
  /// The codes of `dayBoundaryCause` (empty from an older API).
  public let dayBoundaryCauseCodes: [ReasonV1]
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case reconcile, backup, launchd, session
    case servedAt = "served_at"
    case botState = "bot_state"
    case statusStale = "status_stale"
    case botStartedAt = "bot_started_at"
    case sessionCause = "session_cause"
    case nightlyFetch = "nightly_fetch"
    case apiVersion = "api_version"
    case sessionCauseCodes = "session_cause_codes"
    case nextSession = "next_session"
    case nextSessionCause = "next_session_cause"
    case nextSessionCauseCodes = "next_session_cause_codes"
    case dayBoundary = "day_boundary"
    case dayBoundaryCause = "day_boundary_cause"
    case dayBoundaryCauseCodes = "day_boundary_cause_codes"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    servedAt = try c.decode(WireTime.self, forKey: .servedAt)
    botState = try c.decodeNullable(BotState.self, forKey: .botState)
    statusStale = try c.decode(Bool.self, forKey: .statusStale)
    botStartedAt = try c.decodeNullable(WireTime.self, forKey: .botStartedAt)
    reconcile = try c.decode(ReconcileJobV1.self, forKey: .reconcile)
    backup = try c.decode(BackupJobV1.self, forKey: .backup)
    launchd = try c.decode([LaunchdJobV1].self, forKey: .launchd)
    session = try c.decodeNullable(SessionTimesV1.self, forKey: .session)
    sessionCause = try c.decodeNullable(String.self, forKey: .sessionCause)
    sessionCauseCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .sessionCauseCodes) ?? []
    nightlyFetch = try c.decode(NightlyFetchJobV1.self, forKey: .nightlyFetch)
    nextSession = try c.decodeIfPresent(NextSessionV1.self, forKey: .nextSession)
    nextSessionCause = try c.decodeIfPresent(String.self, forKey: .nextSessionCause)
    nextSessionCauseCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .nextSessionCauseCodes) ?? []
    dayBoundary = try c.decodeKnownIfPresent(DayBoundaryV1.self, forKey: .dayBoundary)
    dayBoundaryCause = try c.decodeIfPresent(String.self, forKey: .dayBoundaryCause)
    dayBoundaryCauseCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .dayBoundaryCauseCodes) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(servedAt, forKey: .servedAt)
    try c.encodeNullable(botState, forKey: .botState)
    try c.encode(statusStale, forKey: .statusStale)
    try c.encodeNullable(botStartedAt, forKey: .botStartedAt)
    try c.encode(reconcile, forKey: .reconcile)
    try c.encode(backup, forKey: .backup)
    try c.encode(launchd, forKey: .launchd)
    try c.encodeNullable(session, forKey: .session)
    try c.encodeNullable(sessionCause, forKey: .sessionCause)
    try c.encode(sessionCauseCodes, forKey: .sessionCauseCodes)
    try c.encode(nightlyFetch, forKey: .nightlyFetch)
    try c.encode(apiVersion, forKey: .apiVersion)
    try c.encodeNullable(nextSession, forKey: .nextSession)
    try c.encodeNullable(nextSessionCause, forKey: .nextSessionCause)
    try c.encode(nextSessionCauseCodes, forKey: .nextSessionCauseCodes)
    try c.encodeNullable(dayBoundary, forKey: .dayBoundary)
    try c.encodeNullable(dayBoundaryCause, forKey: .dayBoundaryCause)
    try c.encode(dayBoundaryCauseCodes, forKey: .dayBoundaryCauseCodes)
  }

  /// Why today has no session the bot trades, in the person's language (the bot's words for an unknown code).
  public var sessionCauseText: String? { ApiText.prose(sessionCauseCodes, text: sessionCause) }
}

extension JobsV1 {
  /// Whether `botState` is not known to be the bot's state now: the status these jobs were read with
  /// was old, the bot fell silent since (`response`), or the newest status read failed (`readFailed`).
  /// Judged by the state the jobs carry: they and `response` are read at different moments. A bot they
  /// say stopped stays stopped without a connection.
  public func botUnheard(_ response: StatusResponseV1?, readFailed: Bool) -> Bool {
    statusStale || response?.silent == true || readFailed && botState != .stopped
  }
}
