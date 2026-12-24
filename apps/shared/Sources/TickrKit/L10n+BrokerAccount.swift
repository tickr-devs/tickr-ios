import Foundation

/// The broker account card's words (board PBrokerAccount), in English with their Spanish
/// translation in Resources/Localizable.xcstrings. Both apps show the same words.
public enum BrokerAccountText {
  /// What stands before an account's last four characters.
  public static let mask = "···"

  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.title", defaultValue: "Broker account", bundle: L10n.bundle)
  }
  /// The card's trailing note: when the list was read; argument: the time ("10:04").
  public static func read(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.read", defaultValue: "read \(time)", bundle: L10n.bundle)
  }
  /// The card when the bot's list of accounts could not be read.
  public static var readFailed: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.readFailed", defaultValue: "Couldn't read the broker accounts",
      bundle: L10n.bundle)
  }
  public static var inUse: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.inUse", defaultValue: "In use", bundle: L10n.bundle)
  }
  /// The chosen account's badge while the bot restarts on it.
  public static var chosen: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.chosen", defaultValue: "Chosen", bundle: L10n.bundle)
  }
  /// Under an account the bot cannot trade (cash, futures, crypto).
  public static var marginOnly: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.marginOnly", defaultValue: "The bot trades only a margin account",
      bundle: L10n.bundle)
  }
  /// The line under the accounts; argument: the account in use ("···4821").
  public static func tradingNote(_ account: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.tradingNote",
      defaultValue: "The bot trades on \(account). Margin is the only kind it can use.", bundle: L10n.bundle)
  }
  /// No account chosen yet; argument: the account in use ("···4821").
  public static func notChosenNote(_ account: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.notChosenNote",
      defaultValue: "No account chosen yet: the bot uses \(account) until you choose one.", bundle: L10n.bundle)
  }
  /// The hold card's title; argument: the account ("···5502").
  public static func holdTitle(_ account: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.holdTitle", defaultValue: "Hold to trade on \(account)",
      bundle: L10n.bundle)
  }
  public static var holdLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.holdLine", defaultValue: "The bot restarts on this account",
      bundle: L10n.bundle)
  }
  /// The switch under way; argument: the account ("···5502").
  public static func switching(_ account: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.switching", defaultValue: "Switching to \(account)", bundle: L10n.bundle)
  }
  public static var switchingLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.switchingLine",
      defaultValue: "The bot is restarting · entries resume when it is back", bundle: L10n.bundle)
  }
  public static var missing: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.missing", defaultValue: "Choose an account", bundle: L10n.bundle)
  }
  public static var missingLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.missingLine",
      defaultValue: "Entries are stopped: the account the bot traded is no longer at the broker.", bundle: L10n.bundle)
  }
  public static var tradesOpen: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.tradesOpen", defaultValue: "The bot has open trades", bundle: L10n.bundle)
  }
  public static var tradesOpenLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.tradesOpenLine", defaultValue: "Choose once it is flat", bundle: L10n.bundle)
  }
  public static var stopping: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.stopping", defaultValue: "The bot is stopping", bundle: L10n.bundle)
  }
  public static var stoppingLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.stoppingLine", defaultValue: "Change the account after it stops",
      bundle: L10n.bundle)
  }
  public static var notRead: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.notRead", defaultValue: "Couldn’t read the accounts from the broker",
      bundle: L10n.bundle)
  }
  /// When the list was last read; argument: the time ("09:12").
  public static func lastRead(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.lastRead", defaultValue: "Last read \(time)", bundle: L10n.bundle)
  }
  public static var neverRead: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.neverRead", defaultValue: "Not read yet", bundle: L10n.bundle)
  }
  public static var tryAgain: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.tryAgain", defaultValue: "Try again", bundle: L10n.bundle)
  }
  public static var authorized: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.authorized",
      defaultValue: "Real trading: the account changes only with the authorization key", bundle: L10n.bundle)
  }
  public static var authorizedLine: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.authorizedLine", defaultValue: "Changes are locked in this environment",
      bundle: L10n.bundle)
  }
  public static var blockedOther: LocalizedStringResource {
    LocalizedStringResource("kit.brokerAccount.blockedOther", defaultValue: "The account can’t change now",
      bundle: L10n.bundle)
  }
}
