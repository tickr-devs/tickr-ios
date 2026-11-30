import Foundation

/// Texts of a card whose own read failed (CardStale, board CardStale).
extension L10n {
  /// Strip title: the funnel's read failed over data read earlier.
  static var cardStaleUpdateFunnel: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.update.funnel", defaultValue: "Couldn't update the funnel", bundle: bundle)
  }
  /// Strip title: the funnel's read failed and it has no data.
  static var cardStaleLoadFunnel: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.load.funnel", defaultValue: "Couldn't load the funnel", bundle: bundle)
  }
  /// Strip title: the fast movers' read failed over data read earlier.
  static var cardStaleUpdateMovers: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.update.movers",
      defaultValue: "Couldn't update fast movers", bundle: bundle)
  }
  /// Strip title: the fast movers' read failed and there are none to show.
  static var cardStaleLoadMovers: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.load.movers", defaultValue: "Couldn't load fast movers", bundle: bundle)
  }
  /// Strip title: the read of the symbols the model watches failed over data read earlier.
  static var cardStaleUpdateModel: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.update.model",
      defaultValue: "Couldn't update the watch list", bundle: bundle)
  }
  /// Strip title: the read of the symbols the model watches failed and there are none to show.
  static var cardStaleLoadModel: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.load.model", defaultValue: "Couldn't load the watch list", bundle: bundle)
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
  /// Strip line; arguments: when the shown data was read ("13:02"), time to the next read ("30 s" or "now").
  static func cardStaleShowingNext(_ time: String, _ next: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.showingNext",
      defaultValue: "Showing \(time) · next try in \(next)", bundle: bundle)
  }
  /// Strip line with no next read planned; argument: when the shown data was read.
  static func cardStaleShowing(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.showing", defaultValue: "Showing \(time)", bundle: bundle)
  }
  /// Strip line without data; argument: time to the next read.
  static func cardStaleNoDataNext(_ next: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.noDataNext",
      defaultValue: "No data yet today · next try in \(next)", bundle: bundle)
  }
  /// Strip line without data and no next read planned.
  static var cardStaleNoData: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.noData", defaultValue: "No data yet today", bundle: bundle)
  }
  /// The next read is due.
  static var cardStaleNow: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.now", defaultValue: "now", bundle: bundle)
  }
  /// The Showing tile when the card has no data.
  static var cardStaleNone: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.none", defaultValue: "—", bundle: bundle)
  }
  /// The line once a Try again failed; argument: time to the next read ("15 s").
  static func cardStaleStillFailingIn(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.stillFailingIn",
      defaultValue: "Still couldn't update it. Next automatic try in \(time).", bundle: bundle)
  }
  /// The line once a Try again failed, no next read planned.
  static var cardStaleStillFailing: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.stillFailing", defaultValue: "Still couldn't update it.", bundle: bundle)
  }
  /// The strip's button.
  static var cardStaleRetry: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.retry", defaultValue: "Retry", bundle: bundle)
  }
  /// The sheet's button.
  static var cardStaleTryAgain: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.tryAgain", defaultValue: "Try again", bundle: bundle)
  }
  /// Try again once its read answered.
  static var cardStaleUpdated: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.updated", defaultValue: "Updated", bundle: bundle)
  }
  /// The line once a Try again answered.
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
  /// Sheet tile: time to the next read.
  static var cardStaleNextTryLabel: LocalizedStringResource {
    LocalizedStringResource("kit.cardStale.nextTryLabel", defaultValue: "Next try", bundle: bundle)
  }
}
