import Foundation

/// The broker keys card's words, in English with their Spanish translation in
/// Resources/Localizable.xcstrings. Both apps show the same words.
public enum BrokerKeyText {
  /// The card's title.
  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.title", defaultValue: "Broker keys", bundle: L10n.bundle)
  }
  /// The card when the keys could not be read.
  public static var readFailed: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.readFailed",
      defaultValue: "Couldn't read the broker keys",
      bundle: L10n.bundle)
  }
  public static var paperKey: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.paperKey", defaultValue: "Paper key", bundle: L10n.bundle)
  }
  public static var liveKey: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.liveKey", defaultValue: "Live key", bundle: L10n.bundle)
  }
  public static var newPaperKey: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.newPaperKey", defaultValue: "New paper key", bundle: L10n.bundle)
  }
  public static var newLiveKey: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.newLiveKey", defaultValue: "New live key", bundle: L10n.bundle)
  }
  public static var working: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.working", defaultValue: "Working", bundle: L10n.bundle)
  }
  public static var noAnswer: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.noAnswer", defaultValue: "No answer", bundle: L10n.bundle)
  }
  public static var removing: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.removing", defaultValue: "Removing", bundle: L10n.bundle)
  }
  public static var checked: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.checked", defaultValue: "Checked", bundle: L10n.bundle)
  }
  public static var notChecked: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.notChecked", defaultValue: "Not checked", bundle: L10n.bundle)
  }
  public static var atRestart: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.atRestart", defaultValue: "At restart", bundle: L10n.bundle)
  }
  public static var refused: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.refused", defaultValue: "Refused", bundle: L10n.bundle)
  }
  public static var missing: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.missing", defaultValue: "No key", bundle: L10n.bundle)
  }
  public static var other: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.other", defaultValue: "Not known", bundle: L10n.bundle)
  }
  public static var workingPlain: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.workingPlain",
      defaultValue: "The bot trades with this key.",
      bundle: L10n.bundle)
  }
  public static var noAnswerLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.noAnswerLine",
      defaultValue: "The bot trades with this key, but the broker does not answer for it now. The bot keeps asking.",
      bundle: L10n.bundle)
  }
  public static var removingLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.removingLine",
      defaultValue: "No new trades. The key goes away when every open trade has closed.",
      bundle: L10n.bundle)
  }
  public static var removingNowLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.removingNowLine",
      defaultValue: "No new trades. The bot removes the key now. Stops already placed at the broker stay there.",
      bundle: L10n.bundle)
  }
  public static var checkedLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.checkedLine",
      defaultValue: "It works only after live trading is turned on in Trading mode.",
      bundle: L10n.bundle)
  }
  public static var notCheckedLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.notCheckedLine",
      defaultValue: "The key is set, but the bot has not tried it. It is not in use.",
      bundle: L10n.bundle)
  }
  public static var atRestartLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.atRestartLine",
      defaultValue: "The bot takes this key at its next start. Until then it trades with the current one.",
      bundle: L10n.bundle)
  }
  /// A new key where the bot trades with none now.
  public static var firstAtRestartLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.firstAtRestartLine",
      defaultValue: "The bot takes this key at its next start.", bundle: L10n.bundle)
  }
  public static var refusedLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.refusedLine",
      defaultValue: "The broker does not accept this key.",
      bundle: L10n.bundle)
  }
  public static var missingLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.missingLine",
      defaultValue: "The bot can't trade or watch positions. Stops already placed at the broker stay there.",
      bundle: L10n.bundle)
  }
  public static var missingIdleLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.missingIdleLine",
      defaultValue: "No key is set. The bot does not trade in this mode.",
      bundle: L10n.bundle)
  }
  /// A working key; argument: when the bot last checked it ("9:12").
  public static func workingLine(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.workingLine",
      defaultValue: "The bot trades with this key. Last checked at \(time) New York time.", bundle: L10n.bundle)
  }
  /// Text that is already in the person's language (the cause of a refused key, its last four).
  public static func verbatim(_ text: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.brokerKey.verbatim", defaultValue: "\(text)", bundle: L10n.bundle)
  }
}
