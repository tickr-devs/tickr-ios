import Foundation

// The words of the question a position asks once the broker holds none of it
// (`PositionMismatchV1.brokerHoldsNone`), shared by both apps, in English with their Spanish
// translation in Resources/Localizable.xcstrings.

/// What a position's Protection says once the broker holds none of it.
public enum HandSaleText {
  /// The heading; argument: the symbol.
  public static func headline(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.handSale.headline", defaultValue: "The broker shows no \(symbol)", bundle: L10n.bundle)
  }
  /// The figure of the shares the bot's records hold.
  public static var records: LocalizedStringResource {
    LocalizedStringResource("kit.handSale.records", defaultValue: "Bot records", bundle: L10n.bundle)
  }
  /// The figure of the shares the broker holds.
  public static var atBroker: LocalizedStringResource {
    LocalizedStringResource("kit.handSale.atBroker", defaultValue: "At the broker", bundle: L10n.bundle)
  }
  /// The question over the answer that closes the trade.
  public static var question: LocalizedStringResource {
    LocalizedStringResource("kit.handSale.question", defaultValue: "Did you sell it by hand?", bundle: L10n.bundle)
  }
  /// The held answer that closes the trade from the broker's sale.
  public static var yes: LocalizedStringResource {
    LocalizedStringResource("kit.handSale.yes", defaultValue: "I sold it · close it", bundle: L10n.bundle)
  }
  /// The held answer's title once the bot closed the trade.
  public static var yesDone: LocalizedStringResource {
    LocalizedStringResource("kit.handSale.yesDone", defaultValue: "Closed from your sale", bundle: L10n.bundle)
  }
  /// What the held answer does.
  public static var yesLine: LocalizedStringResource {
    LocalizedStringResource("kit.handSale.yesLine",
      defaultValue: "The bot takes the sale from the broker and closes the trade", bundle: L10n.bundle)
  }
  /// The answer that keeps the position open.
  public static var no: LocalizedStringResource {
    LocalizedStringResource("kit.handSale.no", defaultValue: "I did not sell it", bundle: L10n.bundle)
  }
  /// Beside the answer that keeps it open: what stays so.
  public static var noTail: LocalizedStringResource {
    LocalizedStringResource("kit.handSale.noTail", defaultValue: "entries stay paused", bundle: L10n.bundle)
  }
  /// The heading once the answer was "I did not sell it".
  public static var kept: LocalizedStringResource {
    LocalizedStringResource("kit.handSale.kept", defaultValue: "Kept open · entries stay paused", bundle: L10n.bundle)
  }
  /// Under it; argument: the symbol.
  public static func keptLine(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.handSale.keptLine",
      defaultValue: "The bot keeps reading the broker. Once it shows \(symbol) again, this goes away by itself.",
      bundle: L10n.bundle)
  }
  /// Brings the question back after "I did not sell it".
  public static var askAgain: LocalizedStringResource {
    LocalizedStringResource("kit.handSale.askAgain", defaultValue: "Ask again", bundle: L10n.bundle)
  }
}
