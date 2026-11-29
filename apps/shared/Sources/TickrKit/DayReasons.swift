import Foundation

/// A not-clean day's causes in plain words (board DayReasons): one line per cause, its title and
/// a hint of what it means, with the bot's own text and journal entries kept for "Details" only.
public struct DayReason: Hashable, Sendable, Identifiable {
  /// The cause's place in the day's list.
  public let id: Int
  public let kind: CleanCauseKind
  /// What happened, in plain words, never an id.
  public let title: String
  /// What it means or what to do.
  public let hint: String
  /// The bot's own text of the cause, shown only in "Details".
  public let raw: String
  /// The journal entries that show the cause.
  public let journalSeqs: [Int]

  /// The causes of `clean`, in the bot's order; empty unless the day is not clean.
  public static func list(_ clean: CleanDay) -> [DayReason] {
    guard clean.verdict == .notClean else { return [] }
    return clean.causes.enumerated().map { index, cause in
      DayReason(id: index, kind: cause.kind, title: String(localized: title(cause.kind, count: cause.count)),
        hint: String(localized: hint(cause.kind, count: cause.count)), raw: ApiText.prose(cause.textCodes, text: cause.text),
        journalSeqs: cause.journalSeqs)
    }
  }

  /// The link to "Details" and the title of what it opens.
  public static var details: LocalizedStringResource { L10n.dayReasonDetails }

  /// The journal entries as a line ("Journal rows 18234 and 18240"); nil when there are none.
  public var journalLine: String? {
    guard !journalSeqs.isEmpty else { return nil }
    let seqs = journalSeqs.map(String.init).formatted(.list(type: .and))
    return String(localized: journalSeqs.count == 1 ? L10n.dayReasonJournalRow(seqs) : L10n.dayReasonJournalRows(seqs))
  }

  /// The title of a cause with the bot's `count` of it: the number of orders still unresolved, or
  /// of the passes that found a difference (from two, as one adds nothing). Other kinds, or no
  /// count, keep the plain title.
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
