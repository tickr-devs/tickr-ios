import Foundation

/// The words of the chat with the AI beside the Backtest, and of its dictation.
extension BacktestText {
  /// In an empty chat.
  public static func aiHello(_ percent: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiHello",
      defaultValue: "Say or type what you want to try. AI tries variants on the first \(percent)% of the chosen days and offers rules. The server then checks them on the last days, which AI never sees.",
      bundle: L10n.bundle)
  }
  /// A question to start with.
  public static var aiSuggestLoss: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiSuggestLoss",
      defaultValue: "Why do these rules lose money? Suggest better ones",
      bundle: L10n.bundle)
  }
  public static var aiSuggestFewer: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiSuggestFewer",
      defaultValue: "I want fewer trades, but each one stronger",
      bundle: L10n.bundle)
  }
  public static var aiSuggestStop: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiSuggestStop",
      defaultValue: "Find the stop that works best",
      bundle: L10n.bundle)
  }
  /// A question about the chart on screen.
  public static func aiSuggestTrade(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiSuggestTrade",
      defaultValue: "Why did \(symbol) end this way on this day?",
      bundle: L10n.bundle)
  }
  /// In the empty message field.
  public static var aiPlaceholder: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiPlaceholder", defaultValue: "Say or type what to try", bundle: L10n.bundle)
  }
  public static var aiMessage: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiMessage", defaultValue: "Message to AI", bundle: L10n.bundle)
  }
  /// Under the message field.
  public static var aiContext: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiContext",
      defaultValue: "The answer uses the rules and the days on the screen.",
      bundle: L10n.bundle)
  }
  public static var aiSend: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiSend", defaultValue: "Send", bundle: L10n.bundle)
  }
  public static var aiStop: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiStop", defaultValue: "Stop the answer", bundle: L10n.bundle)
  }
  public static var aiNewChat: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiNewChat", defaultValue: "New chat", bundle: L10n.bundle)
  }
  public static var aiNewChatWhy: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiNewChatWhy",
      defaultValue: "Start a new chat? This one is deleted on all your devices.",
      bundle: L10n.bundle)
  }
  public static var aiKeepChat: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiKeepChat", defaultValue: "Keep this chat", bundle: L10n.bundle)
  }
  public static var aiThinking: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiThinking", defaultValue: "Thinking", bundle: L10n.bundle)
  }
  public static var aiTrying: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiTrying", defaultValue: "Calculating variants", bundle: L10n.bundle)
  }
  public static func aiTried(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiTried", defaultValue: "Calculated \(count) variants", bundle: L10n.bundle)
  }
  public static var aiSeeingTrades: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiSeeingTrades", defaultValue: "Looking at the trades", bundle: L10n.bundle)
  }
  public static var aiSawTrades: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiSawTrades", defaultValue: "Looked at the trades", bundle: L10n.bundle)
  }
  public static var aiSeeingStock: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiSeeingStock", defaultValue: "Looking at the stock", bundle: L10n.bundle)
  }
  public static var aiSawStock: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiSawStock", defaultValue: "Looked at the stock", bundle: L10n.bundle)
  }
  public static var aiProposing: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiProposing",
      defaultValue: "Checking the rules on fresh days",
      bundle: L10n.bundle)
  }
  public static var aiProposed: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiProposed",
      defaultValue: "Checked the rules on fresh days",
      bundle: L10n.bundle)
  }
  /// An answer its reader ended.
  public static var aiStopped: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiStopped", defaultValue: "Stopped", bundle: L10n.bundle)
  }
  public static var aiFailed: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiFailed", defaultValue: "The answer was not finished", bundle: L10n.bundle)
  }
  /// Over the result of proposed rules.
  public static func aiWorkedDays(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiWorkedDays",
      defaultValue: "\(count) days AI worked on",
      bundle: L10n.bundle)
  }
  /// The days AI never saw.
  public static func aiFreshDays(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiFreshDays", defaultValue: "\(count) fresh days", bundle: L10n.bundle)
  }
  /// The result of the rules on the screen over the same days.
  public static func aiNow(_ amount: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiNow", defaultValue: "now \(amount)", bundle: L10n.bundle)
  }
  public static var aiSameRules: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiSameRules", defaultValue: "The same rules", bundle: L10n.bundle)
  }
  public static var aiNewerRules: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiNewerRules",
      defaultValue: "These rules need a newer version of the app.",
      bundle: L10n.bundle)
  }
  public static var aiNoBuys: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiNoBuys",
      defaultValue: "Nothing bought on days AI has not seen.",
      bundle: L10n.bundle)
  }
  public static var aiLoses: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiLoses",
      defaultValue: "In minus on days AI has not seen: these rules do not hold up.",
      bundle: L10n.bundle)
  }
  public static var aiLucky: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiLucky",
      defaultValue: "In plus on fresh days only because of a few best trades.",
      bundle: L10n.bundle)
  }
  public static var aiWorse: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiWorse",
      defaultValue: "In plus on days AI has not seen, but less than the rules on the screen.",
      bundle: L10n.bundle)
  }
  public static var aiBetter: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiBetter",
      defaultValue: "In plus on days AI has not seen, and more than the rules on the screen. One check is not proof yet.",
      bundle: L10n.bundle)
  }
  public static var aiOther: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiOther",
      defaultValue: "Compare the two results before you use these rules.",
      bundle: L10n.bundle)
  }
  /// Saves proposed rules as a set and shows their result.
  public static var aiOpen: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiOpen", defaultValue: "Open in backtest", bundle: L10n.bundle)
  }
  /// A rule that is on and has no number.
  public static var aiOn: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiOn", defaultValue: "on", bundle: L10n.bundle)
  }
  public static var aiUnread: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiUnread", defaultValue: "The chat could not be read", bundle: L10n.bundle)
  }
  public static var aiNotSent: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiNotSent", defaultValue: "The question was not sent", bundle: L10n.bundle)
  }
  public static var aiNotOpened: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiNotOpened", defaultValue: "The rules were not saved", bundle: L10n.bundle)
  }
  public static func aiTooLong(_ count: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.backtest.aiTooLong",
      defaultValue: "Too long by \(count) characters",
      bundle: L10n.bundle)
  }
  public static var dictate: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.dictate", defaultValue: "Dictate", bundle: L10n.bundle)
  }
  public static var dictateDone: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.dictateDone", defaultValue: "Done dictating", bundle: L10n.bundle)
  }
  /// Before the first words; the language may be downloading.
  public static var dictatePreparing: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.dictatePreparing",
      defaultValue: "Getting dictation ready",
      bundle: L10n.bundle)
  }
  public static var dictateListening: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.dictateListening",
      defaultValue: "Listening. Press again when you are done.",
      bundle: L10n.bundle)
  }
  public static var dictateLanguage: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.dictateLanguage", defaultValue: "Dictation language", bundle: L10n.bundle)
  }
  public static var dictateRefused: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.dictateRefused",
      defaultValue: "Allow the microphone for Tickr.bot in the system's Settings to dictate.",
      bundle: L10n.bundle)
  }
  public static var dictateNoMicrophone: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.dictateNoMicrophone",
      defaultValue: "No microphone found",
      bundle: L10n.bundle)
  }
  public static var dictateFailed: LocalizedStringResource {
    LocalizedStringResource("kit.backtest.dictateFailed", defaultValue: "Dictation stopped", bundle: L10n.bundle)
  }
}
