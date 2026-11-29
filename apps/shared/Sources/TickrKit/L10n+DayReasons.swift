import Foundation

// The texts of a not-clean day's causes, apart from L10n.swift to keep it within SwiftLint's length limit.
extension L10n {
  /// The badge of a not-clean day with its number of causes.
  static func needsLook(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.needsLook", defaultValue: "Needs a look · \(count)", bundle: bundle)
  }
  static var dayReasonUnknownOrder: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.unknownOrder", defaultValue: "Orders had no known result at day end", bundle: bundle)
  }
  /// The same, with the number of orders still unresolved ("2 orders had no known result at day end").
  static func dayReasonUnknownOrders(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.unknownOrders",
      defaultValue: "\(count) orders had no known result at day end", bundle: bundle)
  }
  static var dayReasonUnknownOrderHint: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.unknownOrderHint",
      defaultValue: "Check them in the broker app. The bot never sends an order twice.", bundle: bundle)
  }
  static var dayReasonMismatch: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.mismatch", defaultValue: "Records and the broker differed", bundle: bundle)
  }
  /// The same, with the number of reconcile passes and fences that found a difference.
  static func dayReasonMismatches(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.mismatches", defaultValue: "Records and the broker differed \(count) times",
      bundle: bundle)
  }
  static var dayReasonMismatchHint: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.mismatchHint",
      defaultValue: "New entries were paused until they matched again.", bundle: bundle)
  }
  static var dayReasonUnprotected: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.unprotected", defaultValue: "A position was without a confirmed stop", bundle: bundle)
  }
  static var dayReasonUnprotectedHint: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.unprotectedHint",
      defaultValue: "The bot closes it if the stop isn't confirmed in time.", bundle: bundle)
  }
  static var dayReasonSafetyExit: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.safetyExit", defaultValue: "A position was closed for safety", bundle: bundle)
  }
  static var dayReasonSafetyExitHint: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.safetyExitHint",
      defaultValue: "A stop problem, a lost data stream or an emergency command closed it.", bundle: bundle)
  }
  static var dayReasonDayEnd: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.dayEnd", defaultValue: "The day didn't end flat", bundle: bundle)
  }
  static var dayReasonDayEndHint: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.dayEndHint", defaultValue: "Some trades were still open at the end.", bundle: bundle)
  }
  /// The day-end hint with the number of trades still open ("2 trades were still open at the end.").
  static func dayReasonDayEndOpen(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.dayEndOpen", defaultValue: "\(count) trades were still open at the end.",
      bundle: bundle)
  }
  /// The day-end hint when no trade was open: the check failed on the records, not on a position.
  static var dayReasonDayEndDisagreeHint: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.dayEndDisagreeHint",
      defaultValue: "No trade was open, but the records and the broker didn't agree at the end.", bundle: bundle)
  }
  static var dayReasonOther: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.other", defaultValue: "Other reason", bundle: bundle)
  }
  static var dayReasonOtherHint: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.otherHint", defaultValue: "The bot's own words are in Details.", bundle: bundle)
  }
  /// Details: the one journal entry of a cause.
  static func dayReasonJournalRow(_ seqs: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.journalRow", defaultValue: "Journal row \(seqs)", bundle: bundle)
  }
  /// Details: the journal entries of a cause.
  static func dayReasonJournalRows(_ seqs: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.journalRows", defaultValue: "Journal rows \(seqs)", bundle: bundle)
  }
  /// The link and the sheet title that show the bot's own text of each cause.
  static var dayReasonDetails: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.details", defaultValue: "Details", bundle: bundle)
  }
}
