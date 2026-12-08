import Foundation

// The clean-day verdict of days-v1 (docs/api.md, "Clean day").

/// The clean-day verdict of one date.
public enum CleanVerdict: String, FallbackDecodable, Codable, Sendable {
  case clean
  case notClean = "not_clean"
  /// The journal cannot tell yet (the day is not over) or at all; `CleanDay.cause` says why.
  case unknown

  /// A value newer than the app reads as `unknown`.
  public static let fallback = Self.unknown
}

/// What made a day not clean. A kind from a newer bot reads as `other`, never as a failed read.
public enum CleanCauseKind: String, Codable, Sendable, CaseIterable {
  case reconcileMismatch = "reconcile_mismatch"
  case unknownOrderOutcome = "unknown_order_outcome"
  case unprotectedPosition = "unprotected_position"
  case safetyExit = "safety_exit"
  case dayEndNotClean = "day_end_not_clean"
  case other

  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = CleanCauseKind(rawValue: raw) ?? .other
  }
}

/// One time a cause happened: when it began and ended, and the symbol it was about.
public struct CleanOccurrence: Codable, Hashable, Sendable {
  public let at: WireTime
  /// When it ended (the fence cleared, the records agreed again); nil when the journal does not say.
  public let endedAt: WireTime?
  /// The symbol it was about; nil when the bot's records name none.
  public let symbol: String?
  /// The bot's own words for it, kept for the round trip only: the apps describe a cause from its
  /// kind and facts.
  public let text: String
  public let textCodes: [ReasonV1]

  enum CodingKeys: String, CodingKey {
    case at, symbol, text
    case endedAt = "ended_at"
    case textCodes = "text_codes"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    at = try c.decode(WireTime.self, forKey: .at)
    endedAt = try c.decodeNullable(WireTime.self, forKey: .endedAt)
    symbol = try c.decodeNullable(String.self, forKey: .symbol)
    text = try c.decode(String.self, forKey: .text)
    textCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .textCodes) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(at, forKey: .at)
    try c.encodeNullable(endedAt, forKey: .endedAt)
    try c.encodeNullable(symbol, forKey: .symbol)
    try c.encode(text, forKey: .text)
    try c.encode(textCodes, forKey: .textCodes)
  }
}

/// One reason a day was not clean, with the journal entries that show it.
public struct CleanCause: Codable, Hashable, Sendable {
  public let kind: CleanCauseKind
  public let text: String
  public let journalSeqs: [Int]
  /// How many orders, trades or journal rows the cause covers; nil when the bot gives no whole
  /// number or predates the field. A day-end cause can carry 0 (the day did not close flat or
  /// agree with the broker without an open trade), so it is not a trade count to show as such.
  public let count: Int?
  /// `text` as codes (docs/api.md, "Reason codes").
  public let textCodes: [ReasonV1]
  /// Every occurrence's symbol, sorted; empty from a bot that predates the field.
  public let symbols: [String]
  /// The first and the last occurrence's start; nil when there is none.
  public let firstAt: WireTime?
  public let lastAt: WireTime?
  /// How long the records differed (a mismatch) or a position had no verified stop, in seconds;
  /// nil for other kinds or when not known.
  public let impactSeconds: Int?
  /// Each time it happened, oldest first.
  public let occurrences: [CleanOccurrence]

  enum CodingKeys: String, CodingKey {
    case kind, text, count, symbols, occurrences
    case journalSeqs = "journal_seqs"
    case textCodes = "text_codes"
    case firstAt = "first_at"
    case lastAt = "last_at"
    case impactSeconds = "impact_seconds"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    kind = try c.decode(CleanCauseKind.self, forKey: .kind)
    text = try c.decode(String.self, forKey: .text)
    journalSeqs = try c.decode([Int].self, forKey: .journalSeqs)
    count = try c.decodeIfPresent(Int.self, forKey: .count)
    textCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .textCodes) ?? []
    symbols = try c.decodeIfPresent([String].self, forKey: .symbols) ?? []
    firstAt = try c.decodeIfPresent(WireTime.self, forKey: .firstAt)
    lastAt = try c.decodeIfPresent(WireTime.self, forKey: .lastAt)
    impactSeconds = try c.decodeIfPresent(Int.self, forKey: .impactSeconds)
    occurrences = try c.decodeIfPresent([CleanOccurrence].self, forKey: .occurrences) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(kind, forKey: .kind)
    try c.encode(text, forKey: .text)
    try c.encode(journalSeqs, forKey: .journalSeqs)
    try c.encodeNullable(count, forKey: .count)
    try c.encode(textCodes, forKey: .textCodes)
    try c.encode(symbols, forKey: .symbols)
    try c.encodeNullable(firstAt, forKey: .firstAt)
    try c.encodeNullable(lastAt, forKey: .lastAt)
    try c.encodeNullable(impactSeconds, forKey: .impactSeconds)
    try c.encode(occurrences, forKey: .occurrences)
  }
}

/// A date's clean-day verdict and the reconciliation it rests on.
public struct CleanDay: Codable, Hashable, Sendable {
  public let verdict: CleanVerdict
  /// Why the verdict is unknown; nil otherwise.
  public let cause: String?
  /// Every reason the day was not clean; empty unless `verdict` is `notClean`.
  public let causes: [CleanCause]
  /// Reconciliation passes recorded on the date.
  public let reconcileRows: Int
  public let firstReconcileAt: WireTime?
  public let lastReconcileAt: WireTime?
  /// Journal entry of the day-end record; nil when there is none.
  public let dayEndSeq: Int?
  /// `cause` as codes (docs/api.md, "Reason codes"); empty when there is none.
  public let causeCodes: [ReasonV1]
  /// Symbols of positions the bot did not open (the owner's own trades) held that date: never a
  /// cause, shown as a plain line.
  public let ownSymbols: [String]

  enum CodingKeys: String, CodingKey {
    case verdict, cause, causes
    case reconcileRows = "reconcile_rows"
    case firstReconcileAt = "first_reconcile_at"
    case lastReconcileAt = "last_reconcile_at"
    case dayEndSeq = "day_end_seq"
    case causeCodes = "cause_codes"
    case ownSymbols = "own_symbols"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    verdict = try c.decode(CleanVerdict.self, forKey: .verdict)
    cause = try c.decodeNullable(String.self, forKey: .cause)
    causes = try c.decode([CleanCause].self, forKey: .causes)
    reconcileRows = try c.decode(Int.self, forKey: .reconcileRows)
    firstReconcileAt = try c.decodeNullable(WireTime.self, forKey: .firstReconcileAt)
    lastReconcileAt = try c.decodeNullable(WireTime.self, forKey: .lastReconcileAt)
    dayEndSeq = try c.decodeNullable(Int.self, forKey: .dayEndSeq)
    causeCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .causeCodes) ?? []
    ownSymbols = try c.decodeIfPresent([String].self, forKey: .ownSymbols) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(verdict, forKey: .verdict)
    try c.encodeNullable(cause, forKey: .cause)
    try c.encode(causes, forKey: .causes)
    try c.encode(reconcileRows, forKey: .reconcileRows)
    try c.encodeNullable(firstReconcileAt, forKey: .firstReconcileAt)
    try c.encodeNullable(lastReconcileAt, forKey: .lastReconcileAt)
    try c.encodeNullable(dayEndSeq, forKey: .dayEndSeq)
    try c.encode(causeCodes, forKey: .causeCodes)
    try c.encode(ownSymbols, forKey: .ownSymbols)
  }
}
