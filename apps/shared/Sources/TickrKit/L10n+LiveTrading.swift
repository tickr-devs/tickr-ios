import Foundation

/// The words of turning live trading on and off, on the trading mode card and what it opens.
public enum LiveText {
  public static var turnOn: LocalizedStringResource { L10n.commandLiveOn }
  public static var turnOff: LocalizedStringResource { L10n.commandLiveOff }

  // MARK: the card

  public static var onTitle: LocalizedStringResource {
    LocalizedStringResource("kit.live.onTitle", defaultValue: "Real money is trading", bundle: L10n.bundle)
  }
  /// Under it: the account ("Margin ···3307") and the daily loss limit ("$5,000").
  public static func onLine(_ account: String, limit: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.live.onLine", defaultValue: "Account \(account). Daily loss limit \(limit).",
      bundle: L10n.bundle)
  }
  /// Under the row that turns it off.
  public static var offLine: LocalizedStringResource {
    LocalizedStringResource("kit.live.offLine",
      defaultValue: "No new trades. Open ones close by the normal rules.", bundle: L10n.bundle)
  }
  /// The state's badge while the last live trades end.
  public static var turningOff: LocalizedStringResource {
    LocalizedStringResource("kit.live.turningOff", defaultValue: "Turning off", bundle: L10n.bundle)
  }
  /// `open` in this and the other words: the trades still open, nil before the bot's status was read.
  public static func turningOffTitle(_ open: Int?) -> LocalizedStringResource {
    guard let open, open > 0 else { return busyOff }
    return LocalizedStringResource("kit.live.turningOffTitle", defaultValue: "Turning off: \(open) trades still open",
      bundle: L10n.bundle)
  }
  public static var turningOffLine: LocalizedStringResource {
    LocalizedStringResource("kit.live.turningOffLine",
      defaultValue: "No new trades. Paper trading starts once every open trade has closed by the normal rules.",
      bundle: L10n.bundle)
  }

  /// The state's badge until the bot has moved to live trading.
  public static var turningOn: LocalizedStringResource {
    LocalizedStringResource("kit.live.turningOn", defaultValue: "Turning on", bundle: L10n.bundle)
  }
  public static func turningOnTitle(_ open: Int?) -> LocalizedStringResource {
    guard let open, open > 0 else { return busyOn }
    return LocalizedStringResource("kit.live.turningOnTitle",
      defaultValue: "Turning on: \(open) paper trades still open", bundle: L10n.bundle)
  }
  public static func turningOnLine(_ open: Int?) -> LocalizedStringResource {
    guard let open else {
      return LocalizedStringResource("kit.live.turningOnUnknown",
        defaultValue: "No new trades. Live trading starts once open trades have closed by the normal rules.",
        bundle: L10n.bundle)
    }
    guard open > 0 else {
      return LocalizedStringResource("kit.live.turningOnFlat", defaultValue: "The bot restarts with live trading.",
        bundle: L10n.bundle)
    }
    return LocalizedStringResource("kit.live.turningOnLine",
      defaultValue: "No new trades. Live trading starts once all \(open) have closed by the normal rules.",
      bundle: L10n.bundle)
  }
  /// The row that takes a turning on back, and its line.
  public static var stay: LocalizedStringResource {
    LocalizedStringResource("kit.live.stay", defaultValue: "Stay on paper", bundle: L10n.bundle)
  }
  public static var stayLine: LocalizedStringResource {
    LocalizedStringResource("kit.live.stayLine", defaultValue: "Live trading will not start.", bundle: L10n.bundle)
  }

  // MARK: changed limits

  public static var limitsTitle: LocalizedStringResource {
    LocalizedStringResource("kit.live.limitsTitle", defaultValue: "Buying is stopped: confirm the new limit",
      bundle: L10n.bundle)
  }
  /// Under it; `amount` is the changed limit ("$4,000"), nil when none is named.
  public static func limitsLine(_ change: LiveLimitChange, amount: String?) -> LocalizedStringResource {
    switch (change, amount) {
    case (.dailyLoss, let amount?):
      LocalizedStringResource("kit.live.limitsLoss",
        // swiftlint:disable:next line_length
        defaultValue: "You changed the daily loss limit to \(amount). Open trades keep their stops and close by the normal rules.",
        bundle: L10n.bundle)
    case (.position, let amount?):
      LocalizedStringResource("kit.live.limitsPosition",
        // swiftlint:disable:next line_length
        defaultValue: "You changed the largest position to \(amount). Open trades keep their stops and close by the normal rules.",
        bundle: L10n.bundle)
    default:
      LocalizedStringResource("kit.live.limitsOther",
        defaultValue: "You changed your money limits. Open trades keep their stops and close by the normal rules.",
        bundle: L10n.bundle)
    }
  }
  static var nextTomorrowTitle: LocalizedStringResource {
    LocalizedStringResource("kit.live.nextTomorrowTitle", defaultValue: "New limit from tomorrow: confirm it now",
      bundle: L10n.bundle)
  }
  static var nextLaterTitle: LocalizedStringResource {
    LocalizedStringResource("kit.live.nextLaterTitle",
      defaultValue: "New limit from the next trading day: confirm it now", bundle: L10n.bundle)
  }
  /// Under it; `day` is "tomorrow, 04:00 ET".
  public static func nextLine(_ change: LiveLimitChange, amount: String?, day: String) -> LocalizedStringResource {
    switch (change, amount) {
    case (.dailyLoss, let amount?):
      LocalizedStringResource("kit.live.nextLoss",
        defaultValue: "Daily loss limit \(amount) from \(day). Without your confirmation the bot buys nothing from then on.",
        bundle: L10n.bundle)
    case (.position, let amount?):
      LocalizedStringResource("kit.live.nextPosition",
        defaultValue: "Largest position \(amount) from \(day). Without your confirmation the bot buys nothing from then on.",
        bundle: L10n.bundle)
    default:
      LocalizedStringResource("kit.live.nextOther",
        defaultValue: "New money limits from \(day). Without your confirmation the bot buys nothing from then on.",
        bundle: L10n.bundle)
    }
  }
  static var nextTradingDay: LocalizedStringResource {
    LocalizedStringResource("kit.live.nextTradingDay", defaultValue: "the next trading day", bundle: L10n.bundle)
  }
  static func tomorrowAt(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.live.tomorrowAt", defaultValue: "tomorrow, \(time) ET", bundle: L10n.bundle)
  }
  static func easternTime(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.live.easternTime", defaultValue: "\(time) ET", bundle: L10n.bundle)
  }
  /// The button that confirms a changed limit.
  public static func confirm(_ change: LiveLimitChange, amount: String?) -> LocalizedStringResource {
    switch (change, amount) {
    case (.dailyLoss, let amount?):
      LocalizedStringResource("kit.live.confirmLoss", defaultValue: "Confirm \(amount) a day", bundle: L10n.bundle)
    case (.position, let amount?):
      LocalizedStringResource("kit.live.confirmPosition", defaultValue: "Confirm \(amount) a position",
        bundle: L10n.bundle)
    default:
      LocalizedStringResource("kit.live.confirmOther", defaultValue: "Confirm the new limits", bundle: L10n.bundle)
    }
  }
  /// On that button when the limit is another one by now: the card shows the new one.
  public static var confirmAgain: LocalizedStringResource {
    LocalizedStringResource("kit.live.confirmAgain", defaultValue: "The limit changed again: check it, then confirm",
      bundle: L10n.bundle)
  }
  /// Why a hold or that button confirmed nothing: the check cannot be asked for now.
  static var checkUnavailable: LocalizedStringResource {
    LocalizedStringResource("kit.live.checkUnavailable",
      defaultValue: "Face ID or Touch ID is locked or not available now. Unlock the device again, then retry.",
      bundle: L10n.bundle)
  }
  /// The check's name ("Face ID"); before it is known, both.
  public static func name(_ check: StepUpCheck?) -> String {
    switch check {
    case .faceID: String(localized: CommandCardText.faceID)
    case .touchID: String(localized: CommandCardText.touchID)
    case nil: String(localized: eitherCheck)
    }
  }
  static var eitherCheck: LocalizedStringResource {
    LocalizedStringResource("kit.live.eitherCheck", defaultValue: "Face ID or Touch ID", bundle: L10n.bundle)
  }
  /// Under that button; `check` is "Face ID" or "Touch ID".
  public static func confirms(_ check: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.live.confirms", defaultValue: "\(check) confirms.", bundle: L10n.bundle)
  }

  // MARK: a device Apple has not confirmed

  public static func deviceTitle(_ device: ConnectionDevice) -> LocalizedStringResource {
    LocalizedStringResource("kit.live.deviceTitle", defaultValue: "Confirm this \(device.productName) first",
      bundle: L10n.bundle)
  }
  public static func deviceLine(_ device: ConnectionDevice) -> LocalizedStringResource {
    LocalizedStringResource("kit.live.deviceLine",
      // swiftlint:disable:next line_length
      defaultValue: "Apple has to confirm once that the key for live trading is locked in this \(device.productName)'s chip. That happens when you sign in.",
      bundle: L10n.bundle)
  }
  public static var signIn: LocalizedStringResource {
    LocalizedStringResource("kit.live.signIn", defaultValue: "Sign in again", bundle: L10n.bundle)
  }
  public static var signInLine: LocalizedStringResource {
    LocalizedStringResource("kit.live.signInLine", defaultValue: "The bot keeps running.", bundle: L10n.bundle)
  }
  /// A Mac Apple cannot confirm: signing in again would not help.
  public static var elsewhereTitle: LocalizedStringResource {
    LocalizedStringResource("kit.live.elsewhereTitle", defaultValue: "Use your iPhone or iPad for this",
      bundle: L10n.bundle)
  }
  public static var elsewhereLine: LocalizedStringResource {
    LocalizedStringResource("kit.live.elsewhereLine",
      // swiftlint:disable:next line_length
      defaultValue: "Apple confirms the key for live trading on an iPhone, an iPad, or a Mac with macOS 27 or later. Turning live trading off works here too.",
      bundle: L10n.bundle)
  }

  /// A device without Face ID or Touch ID set up: it can keep no key.
  public static var noCheckTitle: LocalizedStringResource {
    LocalizedStringResource("kit.live.noCheckTitle", defaultValue: "Set up Face ID or Touch ID first",
      bundle: L10n.bundle)
  }
  public static var noCheckLine: LocalizedStringResource {
    LocalizedStringResource("kit.live.noCheckLine",
      // swiftlint:disable:next line_length
      defaultValue: "Only a face or a finger confirms live trading. Set it up in this device's settings, or use another device. Turning live trading off works here too.",
      bundle: L10n.bundle)
  }

  // MARK: turning it on

  public static var onQuestion: LocalizedStringResource {
    LocalizedStringResource("kit.live.onQuestion", defaultValue: "Turn on live trading?", bundle: L10n.bundle)
  }
  public static func onAccount(_ account: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.live.onAccount", defaultValue: "The bot will trade real money on \(account).",
      bundle: L10n.bundle)
  }
  public static func lossTitle(_ limit: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.live.lossTitle", defaultValue: "You can lose up to \(limit) a day", bundle: L10n.bundle)
  }
  public static var lossLine: LocalizedStringResource {
    LocalizedStringResource("kit.live.lossLine",
      defaultValue: "That is your daily loss limit. Your trading rules stay the same.", bundle: L10n.bundle)
  }
  /// Under the button on an iPhone or iPad; `check` is "Face ID" or "Touch ID".
  public static func passcodeCannot(_ check: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.live.passcodeCannot", defaultValue: "\(check) confirms. The passcode can't.",
      bundle: L10n.bundle)
  }
  /// The same on the Mac.
  public static func passwordCannot(_ check: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.live.passwordCannot", defaultValue: "\(check) confirms. The Mac password can't.",
      bundle: L10n.bundle)
  }
  public static var busyOn: LocalizedStringResource {
    LocalizedStringResource("kit.live.busyOn", defaultValue: "Turning on live trading", bundle: L10n.bundle)
  }
  /// On the button after the bot's limits turned out to be others than the ones shown.
  public static var limitsChanged: LocalizedStringResource {
    LocalizedStringResource("kit.live.limitsChanged", defaultValue: "Your limits changed: check them, then hold again",
      bundle: L10n.bundle)
  }
  /// On the button of a device whose sign-in has no Face ID or Touch ID key.
  public static var signInAgain: LocalizedStringResource { L10n.proseReasonStepUpKeyMissing }

  // MARK: turning it off

  public static var offQuestion: LocalizedStringResource {
    LocalizedStringResource("kit.live.offQuestion", defaultValue: "Turn off live trading?", bundle: L10n.bundle)
  }
  public static func offExplained(_ open: Int?) -> LocalizedStringResource {
    guard let open else {
      return LocalizedStringResource("kit.live.offExplainedUnknown",
        // swiftlint:disable:next line_length
        defaultValue: "No new trades from now. Open trades close by the normal rules, with their stops. Then the bot goes back to paper.",
        bundle: L10n.bundle)
    }
    guard open > 0 else {
      return LocalizedStringResource("kit.live.offExplainedFlat",
        defaultValue: "No new trades from now. The bot goes back to paper.", bundle: L10n.bundle)
    }
    return LocalizedStringResource("kit.live.offExplained",
      // swiftlint:disable:next line_length
      defaultValue: "No new trades from now. The \(open) open trades close by the normal rules, with their stops. Then the bot goes back to paper.",
      bundle: L10n.bundle)
  }
  public static var busyOff: LocalizedStringResource {
    LocalizedStringResource("kit.live.busyOff", defaultValue: "Turning off live trading", bundle: L10n.bundle)
  }
}
