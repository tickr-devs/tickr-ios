import Foundation

/// The words of a limit's second figure, a share of the account.
extension TradingRulesText {
  /// A share; argument: percent ("5%").
  public static func share(_ percent: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.share", defaultValue: "\(percent) of account", bundle: L10n.bundle)
  }
  /// A limit with both figures; arguments: dollars and the share's words.
  public static func amountOrShare(_ amount: String, _ share: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.amountOrShare", defaultValue: "\(amount) or \(share)", bundle: L10n.bundle)
  }
  /// A share turned off, where the change names nothing else.
  public static var shareOff: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.shareOff", defaultValue: "share off", bundle: L10n.bundle)
  }
  /// The switch of the share.
  public static var useShare: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.useShare",
      defaultValue: "Also a share of the account", bundle: L10n.bundle)
  }
  public static var useShareNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.useShareNote",
      defaultValue: "The smaller of the two counts.", bundle: L10n.bundle)
  }
  /// What the two figures come to now, as the bot says; argument: dollars.
  public static func inForce(_ value: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.inForce", defaultValue: "in force: \(value)", bundle: L10n.bundle)
  }
  /// The same while the app has no answer for the present rules.
  public static var inForceUnknown: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.inForceUnknown", defaultValue: "in force: not known yet", bundle: L10n.bundle)
  }
  /// The same while the bot cannot work it out.
  public static var inForceUnread: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.inForceUnread",
      defaultValue: "the bot has not read the account yet", bundle: L10n.bundle)
  }
  /// The hold card's title when it sets both figures; arguments: dollars and percent.
  public static func setBoth(_ amount: String, _ share: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.setBoth", defaultValue: "Set \(amount) and \(share)", bundle: L10n.bundle)
  }
}
