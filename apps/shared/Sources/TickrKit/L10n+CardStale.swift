import Foundation

/// Texts of a card whose own read failed (CardStale, board CardStale).
extension L10n {
  /// Strip title: the funnel's own read failed while the link to the bot is up.
  static var cardStaleTitleFunnel: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.title.funnel",
      defaultValue: "The bot could not build the funnel", bundle: bundle)
  }
  /// Strip title: the fast movers' own read failed while the link to the bot is up.
  static var cardStaleTitleMovers: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.title.movers",
      defaultValue: "The bot could not build fast movers", bundle: bundle)
  }
  /// Strip title: the read of the symbols the model watches failed while the link is up.
  static var cardStaleTitleModel: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.title.model",
      defaultValue: "The bot could not build the watch list", bundle: bundle)
  }
  /// Title of the sheet a funnel strip opens.
  static var cardStaleSheetFunnel: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.sheet.funnel", defaultValue: "Funnel not updated", bundle: bundle)
  }
  /// Title of the sheet a fast movers strip opens.
  static var cardStaleSheetMovers: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.sheet.movers", defaultValue: "Fast movers not updated", bundle: bundle)
  }
  /// Title of the sheet a Watching closely strip opens.
  static var cardStaleSheetModel: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.sheet.model", defaultValue: "Watch list not updated", bundle: bundle)
  }
  /// Strip line over data read earlier; argument: when the shown data was read ("13:02").
  static func cardStaleShowingLive(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.showingLive",
      defaultValue: "Showing \(time) · the rest of the screen is live", bundle: bundle)
  }
  /// Strip line without data.
  static var cardStaleRestLive: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.restLive", defaultValue: "The rest of the screen is live", bundle: bundle)
  }
  /// The Showing tile when the card has no data.
  static var cardStaleNone: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.none", defaultValue: "—", bundle: bundle)
  }
  /// The line once an Ask again got no answer.
  static var cardStaleStillFailing: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.stillFailing", defaultValue: "Still couldn't update it.", bundle: bundle)
  }
  /// The strip's button: asks the bot for this card's document again.
  static var cardStaleAskAgain: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.askAgain", defaultValue: "Ask again", bundle: bundle)
  }
  /// Ask again once its read answered.
  static var cardStaleUpdated: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.updated", defaultValue: "Updated", bundle: bundle)
  }
  /// The line once an Ask again answered.
  static var cardStaleUpdatedLine: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.updatedLine", defaultValue: "Up to date again", bundle: bundle)
  }
  /// The sheet's plain reason.
  static var cardStaleReason: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.reason",
      defaultValue: "The bot is answering, but this card's own read failed. The rest of the screen is live.", bundle: bundle)
  }
  /// Sheet tile: when the shown data was read.
  static var cardStaleShowingLabel: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.showingLabel", defaultValue: "Showing", bundle: bundle)
  }
}
