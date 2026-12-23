import Foundation

/// The words of the trading rules' history and of putting them back.
extension TradingRulesText {
  public static var history: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.history", defaultValue: "Change history", bundle: L10n.bundle)
  }
  public static var historyEmpty: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.historyEmpty", defaultValue: "No changes yet", bundle: L10n.bundle)
  }
  public static var historyNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.historyNote",
      defaultValue: "Open a change to put the rules back as they were before it.", bundle: L10n.bundle)
  }
  /// In place of the put-back when the bot would also move a setting this screen does not show.
  public static var putBackOthers: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackOthers",
      defaultValue: "This can’t be undone here: another setting of the bot changed since then.", bundle: L10n.bundle)
  }
  /// A history badge: the change waits for the next trading day.
  public static var waits: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.waits", defaultValue: "Waits", bundle: L10n.bundle)
  }
  /// A history badge: the change put earlier rules back.
  public static var putBackBadge: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackBadge", defaultValue: "Put back", bundle: L10n.bundle)
  }
  /// A history badge: the bot could not write the change.
  public static var notSavedBadge: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.notSavedBadge", defaultValue: "Not saved", bundle: L10n.bundle)
  }
  /// A history badge: the change waited, and was cancelled or replaced before it started.
  public static var droppedBadge: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.droppedBadge", defaultValue: "Never started", bundle: L10n.bundle)
  }
  /// A rule's change; arguments: the value before and after.
  public static func change(_ before: String, _ after: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.change", defaultValue: "\(before) → \(after)", bundle: L10n.bundle)
  }
  public static var putBackTitle: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackTitle", defaultValue: "Put the rules back", bundle: L10n.bundle)
  }
  /// Argument: the change's day and time.
  public static func putBackNote(_ moment: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackNote",
      defaultValue: "As they were before the change of \(moment).", bundle: L10n.bundle)
  }
  public static var putBackNothing: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackNothing",
      defaultValue: "The rules already stand as they were before this change.", bundle: L10n.bundle)
  }
  /// The hold card of the put-back sheet.
  public static var putBackHold: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackHold", defaultValue: "Put back", bundle: L10n.bundle)
  }
  /// Under a rule the put-back moves at once.
  public static var lineAtOnce: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.lineAtOnce", defaultValue: "at once", bundle: L10n.bundle)
  }
  /// Under a rule the put-back moves later; argument: when.
  public static func lineFrom(_ day: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.lineFrom", defaultValue: "from \(day)", bundle: L10n.bundle)
  }
  public static var lineCancels: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.lineCancels",
      defaultValue: "the waiting change is cancelled", bundle: L10n.bundle)
  }
}
