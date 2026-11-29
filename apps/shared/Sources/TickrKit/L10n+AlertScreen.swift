import Foundation

/// Texts of the notification settings screen (the Urgent card, the group cards, the health line).
extension AlertText {
  /// Under the screen's title.
  public static var subtitle: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.subtitle", defaultValue: "What reaches you, and where.", bundle: bundle)
  }
  /// The health line when every channel passed its latest morning check.
  public static var allWork: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.allWork", defaultValue: "Telegram and push both work", bundle: bundle)
  }
  /// The health line when the one channel there is passed its morning check.
  public static func oneWorks(_ channel: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.alerts.oneWorks", defaultValue: "\(channel) works", bundle: bundle)
  }
  /// The health line naming a channel that is not known to work, with its state.
  public static func channelState(_ channel: String, _ state: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.alerts.channelState", defaultValue: "\(channel): \(state)", bundle: bundle)
  }
  /// The card of the alerts that are always on.
  public static var urgent: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.urgent", defaultValue: "Urgent", bundle: bundle)
  }
  /// Why the Urgent card's alerts cannot be turned off.
  public static var urgentNote: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.urgentNote",
      defaultValue: "They need you now, so they always come to Telegram and push.", bundle: bundle)
  }
  /// How many alerts a card holds.
  public static func count(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.alerts.count", defaultValue: "\(count) alerts", bundle: bundle)
  }
  /// The row that opens the Urgent card's full list.
  public static func seeAll(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.alerts.seeAll", defaultValue: "See all \(count)", bundle: bundle)
  }
  /// The row that opens a card's alerts one by one.
  public static var chooseEach: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.chooseEach", defaultValue: "Choose for each alert", bundle: bundle)
  }
  /// One line under each group card's title.
  public static var criticalNote: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.criticalNote",
      defaultValue: "Problems that need you soon, which you may route yourself.", bundle: bundle)
  }
  public static var tradingNote: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.tradingNote",
      defaultValue: "Your money during the day: loss limit and fees.", bundle: bundle)
  }
  public static var dayNote: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.dayNote",
      defaultValue: "How the day ended and the server's health.", bundle: bundle)
  }
  public static var labNote: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.labNote",
      defaultValue: "Training and new versions of the model.", bundle: bundle)
  }
  /// The themes of the Urgent card's full list.
  public static var themePositions: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.theme.positions", defaultValue: "Positions and stops", bundle: bundle)
  }
  public static var themeOrders: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.theme.orders", defaultValue: "Orders and the broker", bundle: bundle)
  }
  public static var themeBot: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.theme.bot", defaultValue: "The bot", bundle: bundle)
  }
  public static var themeWatchdog: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.theme.watchdog", defaultValue: "Watchdog", bundle: bundle)
  }
  public static var themeSecurity: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.theme.security", defaultValue: "Security and devices", bundle: bundle)
  }
  public static var themeOther: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.theme.other", defaultValue: "Other", bundle: bundle)
  }
  /// The sample notification on the Urgent card: its tag, title and text.
  public static var example: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.example", defaultValue: "Example", bundle: bundle)
  }
  public static var exampleTitle: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.exampleTitle", defaultValue: "Position without a verified stop", bundle: bundle)
  }
  public static var exampleBody: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.exampleBody",
      defaultValue: "WXYZ 25 sh has no verified stop. New entries are blocked.", bundle: bundle)
  }
  /// VoiceOver's name of a Channel chip: the alert, then the channel.
  public static func chip(_ kind: String, _ channel: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.alerts.chip", defaultValue: "\(kind) · \(channel)", bundle: bundle)
  }
  /// A group card's channel button: every alert of the card on that channel.
  public static func groupAll(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.alerts.groupAll", defaultValue: "All \(count)", bundle: bundle)
  }
  /// A group card's channel button: some of the card's alerts on that channel.
  public static func groupSome(_ on: Int, _ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.alerts.groupSome", defaultValue: "\(on) of \(count)", bundle: bundle)
  }
  /// A group card's channel button: none of the card's alerts on that channel.
  public static var groupOff: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.groupOff", defaultValue: "Off", bundle: bundle)
  }
  /// VoiceOver's name of a group card's channel button: the card, then the channel.
  public static func groupChip(_ group: String, _ channel: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.alerts.groupChip", defaultValue: "\(group) · \(channel)", bundle: bundle)
  }
  /// VoiceOver's hint of a group card's channel button: what a tap does.
  public static var groupChipOnHint: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.groupChipOnHint", defaultValue: "Turns on every alert of this card", bundle: bundle)
  }
  public static var groupChipOffHint: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.groupChipOffHint", defaultValue: "Turns off every alert of this card", bundle: bundle)
  }
  /// The Settings row that opens the screen.
  public static var open: LocalizedStringResource {
    LocalizedStringResource("kit.alerts.open", defaultValue: "Alerts and where they go", bundle: bundle)
  }
}
