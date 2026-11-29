import Foundation

// The button library's own words (mockup page "common", board ButtonLib), shared by both apps, in
// English with their Spanish translation in Resources/Localizable.xcstrings.

extension L10n {
  static var buttonHold: LocalizedStringResource {
    LocalizedStringResource("kit.button.hold", defaultValue: "HOLD", bundle: bundle)
  }
  static var buttonTap: LocalizedStringResource {
    LocalizedStringResource("kit.button.tap", defaultValue: "TAP", bundle: bundle)
  }
  static var buttonSentOnce: LocalizedStringResource {
    LocalizedStringResource("kit.button.sentOnce", defaultValue: "Sent once · waiting for the broker", bundle: bundle)
  }
  static var buttonConfirmHint: LocalizedStringResource {
    LocalizedStringResource("kit.button.confirmHint", defaultValue: "Asks you to confirm first", bundle: bundle)
  }
  static var buttonCancel: LocalizedStringResource {
    LocalizedStringResource("kit.button.cancel", defaultValue: "Cancel", bundle: bundle)
  }
}

/// The button library's words, for the design package's controls.
public enum ButtonText {
  /// The tag of a card acted on by a press-and-hold, and of one acted on by a tap.
  public static var hold: LocalizedStringResource { L10n.buttonHold }
  public static var tap: LocalizedStringResource { L10n.buttonTap }
  /// The consequence line while a sent command waits for the bot's answer.
  public static var sentOnce: LocalizedStringResource { L10n.buttonSentOnce }
  /// VoiceOver's hint on a held card: activating it asks first, with no hold.
  public static var confirmHint: LocalizedStringResource { L10n.buttonConfirmHint }
  /// The confirmation's way out.
  public static var cancel: LocalizedStringResource { L10n.buttonCancel }
}
