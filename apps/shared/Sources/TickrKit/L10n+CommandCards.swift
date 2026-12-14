import Foundation

// The words on the bot commands' action cards (mockup page "common", board ButtonLib), shared by
// both apps, in English with their Spanish translation in Resources/Localizable.xcstrings.

/// A command card's title, its title once done, and its consequence line.
public enum CommandCardText {
  public static var pauseTitle: LocalizedStringResource {
    LocalizedStringResource("kit.card.pauseTitle", defaultValue: "Pause new entries", bundle: L10n.bundle)
  }
  /// The bot's state while its entries are paused, where Settings shows the state ("Running · new
  /// entries paused"); argument: the state's title.
  public static func pausedState(_ state: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.pausedState", defaultValue: "\(state) · new entries paused", bundle: L10n.bundle)
  }
  public static var pauseDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.pauseDone", defaultValue: "Entries paused", bundle: L10n.bundle)
  }
  public static var pauseLine: LocalizedStringResource {
    LocalizedStringResource("kit.card.pauseLine", defaultValue: "Open positions keep their stops", bundle: L10n.bundle)
  }
  public static var resumeTitle: LocalizedStringResource {
    LocalizedStringResource("kit.card.resumeTitle", defaultValue: "Resume entries", bundle: L10n.bundle)
  }
  public static var resumeDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.resumeDone", defaultValue: "Entries resumed", bundle: L10n.bundle)
  }
  public static var resumeLine: LocalizedStringResource {
    LocalizedStringResource("kit.card.resumeLine", defaultValue: "The bot may buy again today", bundle: L10n.bundle)
  }
  public static var startTitle: LocalizedStringResource {
    LocalizedStringResource("kit.card.startTitle", defaultValue: "Start the bot", bundle: L10n.bundle)
  }
  public static var startDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.startDone", defaultValue: "Bot starting", bundle: L10n.bundle)
  }
  public static var startLine: LocalizedStringResource {
    LocalizedStringResource("kit.card.startLine",
      defaultValue: "Preflight first, then trading if every check passes", bundle: L10n.bundle)
  }
  public static var stopTitle: LocalizedStringResource {
    LocalizedStringResource("kit.card.stopTitle", defaultValue: "Stop the bot", bundle: L10n.bundle)
  }
  public static var stopDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.stopDone", defaultValue: "Bot stopped", bundle: L10n.bundle)
  }
  public static var stopLine: LocalizedStringResource {
    LocalizedStringResource("kit.card.stopLine", defaultValue: "Positions stay at the broker with their stops",
      bundle: L10n.bundle)
  }
  public static var cancelDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.cancelDone", defaultValue: "Order cancelled", bundle: L10n.bundle)
  }
  public static var cancelLine: LocalizedStringResource {
    LocalizedStringResource("kit.card.cancelLine", defaultValue: "Cancels the working entry; nothing else changes",
      bundle: L10n.bundle)
  }
  /// A consequence line followed by the owner check it asks for: "… · then Face ID".
  public static func thenBiometry(_ line: String, _ biometry: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.thenBiometry", defaultValue: "\(line) · then \(biometry)", bundle: L10n.bundle)
  }
  public static func closeTitle(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.closeTitle", defaultValue: "Close \(symbol)", bundle: L10n.bundle)
  }
  public static func closeDone(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.closeDone", defaultValue: "Closing \(symbol)…", bundle: L10n.bundle)
  }
  public static func closeLine(_ quantity: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.closeLine",
      defaultValue: "Sells \(quantity) shares at market · stop cancelled first", bundle: L10n.bundle)
  }
  public static func closeAllTitle(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.closeAllTitle", defaultValue: "Close all \(count) positions", bundle: L10n.bundle)
  }
  public static func closeAllDone(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.closeAllDone", defaultValue: "Closing \(count) positions…", bundle: L10n.bundle)
  }
  public static func closeAllLine(_ amount: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.closeAllLine", defaultValue: "Sells everything at market · ≈ \(amount)",
      bundle: L10n.bundle)
  }
  public static func cancelTitle(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.cancelTitle", defaultValue: "Cancel the \(symbol) order", bundle: L10n.bundle)
  }
  /// The owner checks a device offers, named in `thenBiometry`.
  public static var faceID: LocalizedStringResource {
    LocalizedStringResource("kit.card.faceID", defaultValue: "Face ID", bundle: L10n.bundle)
  }
  public static var touchID: LocalizedStringResource {
    LocalizedStringResource("kit.card.touchID", defaultValue: "Touch ID", bundle: L10n.bundle)
  }
  public static var opticID: LocalizedStringResource {
    LocalizedStringResource("kit.card.opticID", defaultValue: "Optic ID", bundle: L10n.bundle)
  }
  public static var passcode: LocalizedStringResource {
    LocalizedStringResource("kit.card.passcode", defaultValue: "the passcode", bundle: L10n.bundle)
  }
  public static var password: LocalizedStringResource {
    LocalizedStringResource("kit.card.password", defaultValue: "your password", bundle: L10n.bundle)
  }
}
