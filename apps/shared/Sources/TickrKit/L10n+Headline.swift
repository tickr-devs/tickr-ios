import Foundation

/// Texts beside the status headline (mockup v108): its detail line, the session countdown and the
/// entry gate's badge (HeadlineFacts.swift).
extension L10n {
  // MARK: Headline detail

  /// The headline while the chosen broker account is missing (board PBrokerAccount).
  static var headlineNoBrokerAccount: LocalizedStringResource {
    LocalizedStringResource("kit.headline.noBrokerAccount", defaultValue: "No broker account · entries stopped",
      bundle: bundle)
  }
  /// Its detail: a press opens Settings at the broker account card.
  static var headlineChooseAccount: LocalizedStringResource {
    LocalizedStringResource("kit.headline.chooseAccount", defaultValue: "Choose one in Settings ›", bundle: bundle)
  }

  /// The headline once the broker key was taken out (board PKeysMap): the bot can send nothing.
  static var headlineNoBrokerKey: LocalizedStringResource {
    LocalizedStringResource("kit.headline.noBrokerKey", defaultValue: "No broker key · no new trades", bundle: bundle)
  }
  /// The headline while the broker key waits for the last trade to close before it goes.
  static var headlineRemovingKey: LocalizedStringResource {
    LocalizedStringResource("kit.headline.removingKey", defaultValue: "Removing the key · no new trades", bundle: bundle)
  }

  /// The headline's detail when no position is open.
  static var headlineNoOpenPosition: LocalizedStringResource {
    LocalizedStringResource("kit.headline.noOpenPosition", defaultValue: "No open position", bundle: bundle)
  }
  /// The headline's detail with no position open but own entry orders working (mockup v160):
  /// "1 entry order working"; argument: how many.
  static var headlineEntryWorking: LocalizedStringResource {
    LocalizedStringResource("kit.headline.entryWorking", defaultValue: "1 entry order working", bundle: bundle)
  }
  static func headlineEntriesWorking(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.entriesWorking", defaultValue: "\(count) entry orders working", bundle: bundle)
  }
  /// With positions open and own entry orders working (mockup v162): "2 positions protected ·
  /// 1 entry working", the positions' part first (`headlinePositionsProtected` when every one is
  /// protected, else `headlineProtectedPositions`).
  static func headlineWithEntries(_ positions: String, _ entries: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.withEntries", defaultValue: "\(positions) · \(entries)", bundle: bundle)
  }
  static var headlinePositionProtected: LocalizedStringResource {
    LocalizedStringResource("kit.headline.positionProtected", defaultValue: "1 position protected", bundle: bundle)
  }
  static func headlinePositionsProtected(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.positionsProtected", defaultValue: "\(count) positions protected", bundle: bundle)
  }
  static var headlineEntryWorkingShort: LocalizedStringResource {
    LocalizedStringResource("kit.headline.entryWorkingShort", defaultValue: "1 entry working", bundle: bundle)
  }
  static func headlineEntriesWorkingShort(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.entriesWorkingShort", defaultValue: "\(count) entries working", bundle: bundle)
  }
  /// The headline's detail with open positions; arguments: how many are open, and how many of
  /// them a stop protects (verified at the broker, or watched by the bot).
  static func headlineProtectedPositions(_ count: Int, _ protected: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.protectedPositions",
      defaultValue: "\(count) open · \(protected) protected", bundle: bundle)
  }

  /// The headline while the trading gate is closed by configuration (mockup v109).
  static var headlineEntriesOff: LocalizedStringResource {
    LocalizedStringResource("kit.headline.entriesOff", defaultValue: "Entries off", bundle: bundle)
  }
  /// Its detail.
  static var headlineGateClosedInConfig: LocalizedStringResource {
    LocalizedStringResource("kit.headline.gateClosedInConfig", defaultValue: "trading gate closed in config",
      bundle: bundle)
  }

  /// The holding headline's detail with one position.
  static var headlineStopVerified: LocalizedStringResource {
    LocalizedStringResource("kit.headline.stopVerified", defaultValue: "stop verified", bundle: bundle)
  }
  /// The holding headline's detail with several positions.
  static var headlineStopsVerified: LocalizedStringResource {
    LocalizedStringResource("kit.headline.stopsVerified", defaultValue: "stops verified", bundle: bundle)
  }

  // MARK: Session countdown

  /// Before the bot's trading day starts: the label in front of the time left.
  static var countdownOpensIn: LocalizedStringResource {
    LocalizedStringResource("kit.countdown.opensIn", defaultValue: "Trading starts in", bundle: bundle)
  }
  /// Inside the bot's trading day: the label in front of the time left.
  static var countdownClosesIn: LocalizedStringResource {
    LocalizedStringResource("kit.countdown.closesIn", defaultValue: "Trading ends in", bundle: bundle)
  }
  /// A day or more before the bot's trading day starts: the label in front of its weekday and time.
  static var countdownOpensOn: LocalizedStringResource {
    LocalizedStringResource("kit.countdown.opensOn", defaultValue: "Trading starts", bundle: bundle)
  }
  /// The next start a day or more away; arguments: its abbreviated weekday, its New York time.
  static func countdownWeekdayTime(_ weekday: String, _ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.countdown.weekdayTime", defaultValue: "\(weekday) \(time)", bundle: bundle)
  }
  /// The time left, an hour or more; arguments: whole hours, then minutes. Abbreviated units take
  /// no plural forms in either language ("h", "m"), so any count reads right.
  static func countdownHoursMinutes(_ hours: Int, _ minutes: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.countdown.hoursMinutes", defaultValue: "\(hours)\u{00A0}h \(minutes)\u{00A0}m", bundle: bundle)
  }
  /// The time left under an hour; argument: whole minutes (an abbreviated unit, no plural forms).
  static func countdownMinutes(_ minutes: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.countdown.minutes", defaultValue: "\(minutes)\u{00A0}m", bundle: bundle)
  }

  // MARK: Entry gate badge

  /// The bot may enter now.
  static var gateOpen: LocalizedStringResource {
    LocalizedStringResource("kit.entryGate.open", defaultValue: "Entries open", bundle: bundle)
  }
  /// No entry now for an ordinary reason that passes by itself.
  static var gateWaiting: LocalizedStringResource {
    LocalizedStringResource("kit.entryGate.waiting", defaultValue: "No new entries", bundle: bundle)
  }
  /// The bot refuses entries for a reason that needs a look.
  static var gateBlocked: LocalizedStringResource {
    LocalizedStringResource("kit.entryGate.blocked", defaultValue: "Entries blocked", bundle: bundle)
  }
  /// The operator's entry stop is on.
  static var gatePaused: LocalizedStringResource {
    LocalizedStringResource("kit.entryGate.paused", defaultValue: "Entries paused", bundle: bundle)
  }
  /// The trading gate is closed (configuration or the Production lock).
  static var gateClosed: LocalizedStringResource {
    LocalizedStringResource("kit.entryGate.closed", defaultValue: "Gate closed", bundle: bundle)
  }
<<<<<<< HEAD
=======
  /// The headline while a close waits for the broker to confirm that its stop is off.
  static func headlineCloseWaits(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.closeWaits", defaultValue: "\(symbol): the close is waiting", bundle: bundle)
  }
  /// Of every close that waits: both named, or how many from three on.
  static func headlineCloseWaits(_ symbols: [String]) -> LocalizedStringResource {
    guard let first = symbols.first, let last = symbols.last, symbols.count > 1 else {
      return headlineCloseWaits(symbols.first ?? "")
    }
    return symbols.dropFirst().count == 1
      ? LocalizedStringResource("kit.headline.twoClosesWait",
        defaultValue: "\(first) and \(last): the closes are waiting", bundle: bundle)
      : LocalizedStringResource("kit.headline.manyClosesWait",
        defaultValue: "\(symbols.count) closes are waiting", bundle: bundle)
  }
  /// Every position the bot is selling: both named, or how many from three on.
  static func headlineClosing(_ symbols: [String]) -> LocalizedStringResource {
    guard let first = symbols.first, let last = symbols.last, symbols.count > 1 else {
      return headlineClosing(symbols.first ?? "")
    }
    return symbols.dropFirst().count == 1
      ? LocalizedStringResource("kit.headline.closingTwo", defaultValue: "Closing \(first) and \(last)", bundle: bundle)
      : LocalizedStringResource("kit.headline.closingMany",
        defaultValue: "Closing \(symbols.count) positions", bundle: bundle)
  }
  /// Under a waiting close; `partSold`: the close sold a part before it had to wait.
  static func headlineCloseWaitsLine(partSold: Bool) -> LocalizedStringResource {
    partSold ? headlineRestWaits : headlineNothingSold
  }
  private static var headlineNothingSold: LocalizedStringResource {
    LocalizedStringResource("kit.headline.closeWaitsLine",
      defaultValue: "Nothing is sold yet. Look in the broker app.", bundle: bundle)
  }
  private static var headlineRestWaits: LocalizedStringResource {
    LocalizedStringResource("kit.headline.closeWaitsPartLine",
      defaultValue: "Nothing more is sold. Look in the broker app.", bundle: bundle)
  }
>>>>>>> origin/main
}
