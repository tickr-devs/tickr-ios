import Foundation

/// A not-clean day's causes in plain words (board DayReasons, approved look B): each cause's
/// title, what it means, its facts (symbols, when, how many times, what it cost) and every time it
/// happened. Never the bot's own text, codes or journal rows.
public struct DayReason: Hashable, Sendable, Identifiable {
  /// One fact of a cause, a label over its value ("Symbols" / "ABCD, KLMN").
  public struct Fact: Hashable, Sendable, Identifiable {
    public let label: String
    public let value: String
    public var id: String { label }
  }

  /// One time a cause happened, as a row: its time, its symbol and when it ended.
  public struct Occurrence: Hashable, Sendable, Identifiable {
    public let id: Int
    /// "11:02".
    public let time: String
    public let symbol: String?
    /// "until 11:03"; nil when the bot does not know the end.
    public let until: String?
  }

  /// The cause's place in the day's list.
  public let id: Int
  public let kind: CleanCauseKind
  /// What happened, in plain words, never an id.
  public let title: String
  /// What it means or what to do.
  public let hint: String
  /// Symbols, when, times and impact, each only when the bot sent it.
  public let facts: [Fact]
  /// Each time it happened, oldest first; empty from a bot that predates them.
  public let occurrences: [Occurrence]

  /// The causes of `clean`, in the bot's order; empty unless the day is not clean.
  public static func list(_ clean: CleanDay) -> [DayReason] {
    guard clean.verdict == .notClean else { return [] }
    return clean.causes.enumerated().map { index, cause in
      DayReason(id: index, kind: cause.kind, title: String(localized: title(cause.kind, count: cause.count)),
        hint: String(localized: hint(cause.kind, count: cause.count)), facts: facts(cause),
        occurrences: cause.occurrences.enumerated().map { place, occurrence in
          Occurrence(id: place, time: ClockText.minutes(occurrence.at.date), symbol: occurrence.symbol,
            until: occurrence.endedAt.map { String(localized: L10n.dayReasonUntil(ClockText.minutes($0.date))) })
        })
    }
  }

  /// The badge that opens the causes ("Needs a look · 2 ›") and the title of what it opens.
  public static func link(_ clean: CleanDay) -> String { String(localized: L10n.needsLookLink(clean.causes.count)) }
  public static func sheetTitle(_ clean: CleanDay) -> LocalizedStringResource { L10n.needsLook(clean.causes.count) }
  /// The link to every occurrence of a cause and the title of what it opens.
  public static var everyTime: LocalizedStringResource { L10n.dayReasonEveryTime }

  /// The owner's own trades of the day as one plain line ("Your own trades in the account: SOFI,
  /// UK."); nil when there were none.
  public static func ownTrades(_ clean: CleanDay) -> String? {
    guard !clean.ownSymbols.isEmpty else { return nil }
    return String(localized: L10n.dayReasonOwnTrades(clean.ownSymbols.formatted(.list(type: .and, width: .narrow).locale(.app))))
  }

  static func facts(_ cause: CleanCause) -> [Fact] {
    var facts: [Fact] = []
    if !cause.symbols.isEmpty {
      let symbols = cause.symbols.formatted(.list(type: .and, width: .narrow).locale(.app))
      facts.append(Fact(label: String(localized: L10n.dayReasonSymbols), value: symbols))
    }
    if let first = cause.firstAt {
      let from = ClockText.minutes(first.date)
      let to = cause.lastAt.map { ClockText.minutes($0.date) } ?? from
      facts.append(Fact(label: String(localized: L10n.dayReasonWhen),
        value: String(localized: from == to ? L10n.dayReasonAt(from) : L10n.dayReasonBetween(from, to))))
    }
    if cause.kind != .dayEndNotClean, !cause.occurrences.isEmpty {
      let times = cause.occurrences.count.formatted(.number.locale(Wire.numberLocale))
      facts.append(Fact(label: String(localized: L10n.dayReasonTimes), value: times))
    }
    if let seconds = cause.impactSeconds, let label = impactLabel(cause.kind) {
      facts.append(Fact(label: String(localized: label), value: Elapsed.text(seconds: seconds)))
    }
    return facts
  }

  /// What `impact_seconds` measures for a kind; nil for a kind that has none.
  static func impactLabel(_ kind: CleanCauseKind) -> LocalizedStringResource? {
    switch kind {
    case .reconcileMismatch: L10n.dayReasonPaused
    case .unprotectedPosition: L10n.dayReasonWithoutStop
    default: nil
    }
  }

  /// The title of a cause with the bot's `count` of it: the number of orders still unresolved, or
  /// of the times the records differed (from two, as one adds nothing). Other kinds, or no count,
  /// keep the plain title.
  static func title(_ kind: CleanCauseKind, count: Int?) -> LocalizedStringResource {
    switch (kind, count) {
    case (.unknownOrderOutcome, let count?) where count > 0: L10n.dayReasonUnknownOrders(count)
    case (.reconcileMismatch, let count?) where count > 1: L10n.dayReasonMismatches(count)
    default: title(kind)
    }
  }

  /// The hint of a cause with the bot's `count` of it: a day-end cause says how many trades were
  /// still open, or, with none open, that the records disagreed. Other kinds keep the plain hint.
  static func hint(_ kind: CleanCauseKind, count: Int?) -> LocalizedStringResource {
    switch (kind, count) {
    case (.dayEndNotClean, 0?): L10n.dayReasonDayEndDisagreeHint
    case (.dayEndNotClean, let count?): L10n.dayReasonDayEndOpen(count)
    default: hint(kind)
    }
  }

  static func title(_ kind: CleanCauseKind) -> LocalizedStringResource {
    switch kind {
    case .unknownOrderOutcome: L10n.dayReasonUnknownOrder
    case .reconcileMismatch: L10n.dayReasonMismatch
    case .unprotectedPosition: L10n.dayReasonUnprotected
    case .safetyExit: L10n.dayReasonSafetyExit
    case .dayEndNotClean: L10n.dayReasonDayEnd
    case .other: L10n.dayReasonOther
    }
  }

  static func hint(_ kind: CleanCauseKind) -> LocalizedStringResource {
    switch kind {
    case .unknownOrderOutcome: L10n.dayReasonUnknownOrderHint
    case .reconcileMismatch: L10n.dayReasonMismatchHint
    case .unprotectedPosition: L10n.dayReasonUnprotectedHint
    case .safetyExit: L10n.dayReasonSafetyExitHint
    case .dayEndNotClean: L10n.dayReasonDayEndHint
    case .other: L10n.dayReasonOtherHint
    }
  }
}

public extension CleanDay {
  /// "Needs a look · 2": the badge of a not-clean day with its number of causes.
  var needsLookTitle: String { String(localized: L10n.needsLook(causes.count)) }
}
