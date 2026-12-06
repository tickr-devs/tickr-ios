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
  /// The same, with the number of times the records differed.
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
    LocalizedStringResource("kit.dayReason.otherHint",
      defaultValue: "A newer bot sent a reason this app doesn't know yet. Update the app to read it.", bundle: bundle)
  }
  /// The badge as the link that opens the causes ("Needs a look · 2 ›").
  static func needsLookLink(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.needsLookLink", defaultValue: "Needs a look · \(count) ›", bundle: bundle)
  }
  /// A cause's facts: the symbols it was about.
  static var dayReasonSymbols: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.symbols", defaultValue: "Symbols", bundle: bundle)
  }
  /// A cause's facts: when it happened.
  static var dayReasonWhen: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.when", defaultValue: "When", bundle: bundle)
  }
  /// When, one time ("10:42 ET").
  static func dayReasonAt(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.at", defaultValue: "\(time) ET", bundle: bundle)
  }
  /// When, from the first time to the last ("11:02–11:41 ET").
  static func dayReasonBetween(_ from: String, _ to: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.between", defaultValue: "\(from)–\(to) ET", bundle: bundle)
  }
  /// A cause's facts: how many times it happened.
  static var dayReasonTimes: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.times", defaultValue: "Times", bundle: bundle)
  }
  /// A mismatch's impact: how long new entries were paused.
  static var dayReasonPaused: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.paused", defaultValue: "Entries paused", bundle: bundle)
  }
  /// An unprotected position's impact: how long it had no confirmed stop.
  static var dayReasonWithoutStop: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.withoutStop", defaultValue: "Without a stop", bundle: bundle)
  }
  /// The link to every time a cause happened, and the title of what it opens.
  static var dayReasonEveryTime: LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.everyTime", defaultValue: "Every time", bundle: bundle)
  }
  /// One time a cause happened: when it ended ("until 11:03").
  static func dayReasonUntil(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.until", defaultValue: "until \(time)", bundle: bundle)
  }
  /// The owner's own trades of the day, never a cause ("Your own trades in the account: SOFI, UK.").
  static func dayReasonOwnTrades(_ symbols: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayReason.ownTrades", defaultValue: "Your own trades in the account: \(symbols).",
      bundle: bundle)
  }
}
