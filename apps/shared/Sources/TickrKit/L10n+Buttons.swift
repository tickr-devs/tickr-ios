import Foundation

// The button library's own words (mockup page "common", board ButtonLib), shared by both apps, in
// English with their Spanish translation in Resources/Localizable.xcstrings.

extension L10n {
  static var buttonHold: LocalizedStringResource {
    LocalizedStringResource("kit.button.hold", defaultValue: "Hold", bundle: bundle)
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
  static var buttonRefusedSwitched: LocalizedStringResource {
    LocalizedStringResource("kit.button.refusedSwitched",
      defaultValue: "Not sent: the screen switched between the demo day and your bot. Hold again to send.", bundle: bundle)
  }
  static var buttonRefusedUnwired: LocalizedStringResource {
    LocalizedStringResource("kit.button.refusedUnwired",
      defaultValue: "Not sent: commands can’t be sent from here. Send it from the main window.", bundle: bundle)
  }
}

/// The button library's words, for the design package's controls.
public enum ButtonText {
  /// The tag of a card acted on by a press-and-hold. A plain press carries no tag.
  public static var hold: LocalizedStringResource { L10n.buttonHold }
  /// The consequence line while a sent command waits for the bot's answer.
  public static var waiting: LocalizedStringResource { L10n.buttonWaiting }
  /// The consequence line while the device asks the owner first: nothing is sent yet.
  public static var confirming: LocalizedStringResource { L10n.buttonConfirming }
  /// VoiceOver's hint on a held card: activating it asks first, with no hold.
  public static var confirmHint: LocalizedStringResource { L10n.buttonConfirmHint }
  /// The confirmation's way out.
  public static var cancel: LocalizedStringResource { L10n.buttonCancel }
  /// The notice after a hold held to its end that sent nothing (`HoldRefusal`).
  public static func refused(_ cause: HoldRefusal.Cause) -> LocalizedStringResource {
    switch cause {
    case .switched: L10n.buttonRefusedSwitched
    case .unwired: L10n.buttonRefusedUnwired
    }
  }
}
