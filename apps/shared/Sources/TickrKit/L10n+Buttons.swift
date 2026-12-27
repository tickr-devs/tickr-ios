import Foundation

// The button library's own words (mockup page "common", board ButtonLib), shared by both apps, in
// English with their Spanish translation in Resources/Localizable.xcstrings.

extension L10n {
  static var buttonHold: LocalizedStringResource {
    LocalizedStringResource("kit.button.hold", defaultValue: "Hold", bundle: bundle)
  }
  static var buttonKeepHolding: LocalizedStringResource {
    LocalizedStringResource("kit.button.keepHolding", defaultValue: "Keep holding", bundle: bundle)
  }
  static var buttonNoLink: LocalizedStringResource {
    LocalizedStringResource("kit.button.noLink", defaultValue: "No link to the bot", bundle: bundle)
  }
  static var buttonSilent: LocalizedStringResource {
    LocalizedStringResource("kit.button.silent", defaultValue: "Bot not answering", bundle: bundle)
  }
  static var buttonStopped: LocalizedStringResource {
    LocalizedStringResource("kit.button.stopped", defaultValue: "Bot stopped", bundle: bundle)
  }
  static var buttonPastDay: LocalizedStringResource {
    LocalizedStringResource("kit.button.pastDay", defaultValue: "Off while a past day is shown", bundle: bundle)
  }
  static var buttonStopping: LocalizedStringResource {
    LocalizedStringResource("kit.button.stopping", defaultValue: "The bot is stopping", bundle: bundle)
  }
  static var buttonClosing: LocalizedStringResource {
    LocalizedStringResource("kit.button.closing", defaultValue: "Already closing", bundle: bundle)
  }
  static func buttonWaits(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.button.waits", defaultValue: "Waits until \(symbol) is closed", bundle: bundle)
  }
  static var buttonWaiting: LocalizedStringResource {
    LocalizedStringResource("kit.button.waiting", defaultValue: "Waiting for the bot", bundle: bundle)
  }
  static var buttonConfirming: LocalizedStringResource {
    LocalizedStringResource("kit.button.confirming", defaultValue: "Confirm it is you", bundle: bundle)
  }
  static var buttonConfirmHint: LocalizedStringResource {
    LocalizedStringResource("kit.button.confirmHint", defaultValue: "Asks you to confirm first", bundle: bundle)
  }
  static var buttonCancel: LocalizedStringResource {
    LocalizedStringResource("kit.button.cancel", defaultValue: "Cancel", bundle: bundle)
  }
  static var buttonMissedTap: LocalizedStringResource {
    #if os(macOS)
    LocalizedStringResource("kit.button.missedClick",
      defaultValue: "Not counted: the buttons had just moved. Click again.", bundle: bundle)
    #else
    LocalizedStringResource("kit.button.missedTap",
      defaultValue: "Not counted: the buttons had just moved. Tap again.", bundle: bundle)
    #endif
  }
  static var buttonMissedHold: LocalizedStringResource {
    LocalizedStringResource("kit.button.missedHold",
      defaultValue: "Not counted: the buttons had just moved. Hold again.", bundle: bundle)
  }
  static var buttonMissedLong: LocalizedStringResource {
    #if os(macOS)
    LocalizedStringResource("kit.button.missedLongClick", defaultValue: "Not counted: click it briefly.", bundle: bundle)
    #else
    LocalizedStringResource("kit.button.missedLong", defaultValue: "Not counted: tap it briefly.", bundle: bundle)
    #endif
  }
  static var buttonRefusedSwitched: LocalizedStringResource {
    LocalizedStringResource("kit.button.refusedSwitched",
      defaultValue: "Not sent: the screen switched between the demo day and your bot. Hold again to send.", bundle: bundle)
  }
  static var buttonRefusedUnwired: LocalizedStringResource {
    LocalizedStringResource("kit.button.refusedUnwired",
      defaultValue: "Not sent: commands can’t be sent from here. Send it from the main window.", bundle: bundle)
  }
}

/// Why a command's button is off, said in the button.
public enum CommandRest: Hashable, Sendable {
  /// The app cannot reach the bot's API.
  case noLink
  /// The API answers, but the bot's status is old or missing: it may be down.
  case silent
  /// The bot is off, by its own word or by its schedule: it takes no command.
  case stopped
  /// The screen shows a day already over.
  case pastDay
  /// The bot was told to stop and takes nothing else.
  case stopping
  /// What it would close is being closed.
  case closing
  /// Close all rests until this position's own close ended.
  case waits(String)

  public var text: LocalizedStringResource {
    switch self {
    case .noLink: L10n.buttonNoLink
    case .silent: L10n.buttonSilent
    case .stopped: L10n.buttonStopped
    case .pastDay: L10n.buttonPastDay
    case .stopping: L10n.buttonStopping
    case .closing: L10n.buttonClosing
    case .waits(let symbol): L10n.buttonWaits(symbol)
    }
  }

  /// No running bot answers now: every command is off until one does.
  public var cutOff: Bool {
    switch self {
    case .noLink, .silent, .stopped: true
    case .pastDay, .stopping, .closing, .waits: false
    }
  }

  /// Why the last read allows no command; nil with a fresh status. `failed`: that read got no
  /// answer; `offBySchedule`: the bot is meant to be off now.
  public static func link(_ response: StatusResponseV1?, failed: Bool, offBySchedule: Bool) -> CommandRest? {
    guard !failed, let response else { return .noLink }
    guard response.stale || response.status == nil else { return nil }
    return offBySchedule || response.restsStopped ? .stopped : .silent
  }
}

/// The button library's words, for the design package's controls.
public enum ButtonText {
  /// The second line of a card acted on by a press-and-hold, at rest and while it is held. A plain
  /// press has none.
  public static var hold: LocalizedStringResource { L10n.buttonHold }
  public static var keepHolding: LocalizedStringResource { L10n.buttonKeepHolding }
  /// The second line while a sent command waits for the bot's answer.
  public static var waiting: LocalizedStringResource { L10n.buttonWaiting }
  /// The second line while the device asks the owner first: nothing is sent yet.
  public static var confirming: LocalizedStringResource { L10n.buttonConfirming }
  /// VoiceOver's hint on a held card: activating it asks first, with no hold.
  public static var confirmHint: LocalizedStringResource { L10n.buttonConfirmHint }
  /// The confirmation's way out.
  public static var cancel: LocalizedStringResource { L10n.buttonCancel }
  /// The notice after a hold held to its end that sent nothing, or a press a small card did not
  /// count (`HoldRefusal`).
  public static func refused(_ cause: HoldRefusal.Cause) -> LocalizedStringResource {
    switch cause {
    case .switched: L10n.buttonRefusedSwitched
    case .unwired: L10n.buttonRefusedUnwired
    case .missed(let reason): missed(reason)
    }
  }
  /// Under a button whose press did not count, for a moment.
  public static func missed(_ reason: PressMiss) -> LocalizedStringResource {
    switch reason {
    case .movedTap: L10n.buttonMissedTap
    case .movedHold: L10n.buttonMissedHold
    case .long: L10n.buttonMissedLong
    }
  }
}
