import Foundation

/// When a data card's own read last answered and whether the latest one failed (board CardStale). A model keeps one per card it reads on its own (the funnel, the fast
/// movers, the model's watched symbols), so the card can say how old what it shows is.
public struct CardRead: Equatable, Sendable {
  /// When the data the card shows was read; nil before a read of the shown day answered.
  public private(set) var readAt: Date?
  /// The latest read's failure as the API client describes it; nil once one answers.
  public private(set) var failure: String?

  public init() {}

  /// A read answered at `now`.
  public mutating func answered(at now: Date = .now) {
    readAt = now
    failure = nil
  }

  /// A read failed with `detail`; nil (a cancelled read) keeps the failure seen before.
  public mutating func failed(_ detail: String?) {
    failure = detail ?? failure
  }

  /// Whether the card may keep showing what it read before the failure: only data of the shown
  /// day this read itself answered, which the strip then dates ("Showing 13:02").
  public var keepsShown: Bool { readAt != nil }

  /// Whether `shown` stays after a read of `day` failed with `error`: only a document of that day, and
  /// then without a link (the header speaks for it) or when this card's own reads showed it.
  public func keeps(_ shown: (some DayDocument)?, of day: WireDate, after error: Error) -> Bool {
    shown?.documentDay == day && (keepsShown || ErrorText.isLinkFailure(error))
  }

  /// What the card's strip says, or nil while its reads answer. `hasData`: the card still shows
  /// something it read.
  public func stale(_ card: CardStale.Card, hasData: Bool) -> CardStale? {
    failure.map { CardStale(card, shownAt: hasData ? readAt : nil, detail: $0) }
  }
}

/// A data card whose own read failed while the link to the bot is up (board CardStale): one amber
/// strip at the card's bottom says which document the bot could not build, that the rest of the
/// screen is live and how old the shown data is, with no countdown (the socket pushes the card
/// the moment the bot builds it), and opens a sheet with the reason and Ask again. While the link
/// itself is down the connection state in the header speaks for every card instead.
public struct CardStale: Equatable, Sendable {
  /// The cards that read on their own (Today and Positions come with /status, whose failure is the
  /// link's).
  public enum Card: Equatable, Sendable {
    case funnel, movers, model
  }

  public let card: Card
  /// When the data the card still shows was read; nil when it shows none.
  public let shownAt: Date?
  /// The failure as the API client describes it: only behind "Show technical details".
  public let detail: String

  public init(_ card: Card, shownAt: Date?, detail: String) {
    self.card = card
    self.shownAt = shownAt
    self.detail = detail
  }

  /// The strip's title: "The bot could not build the funnel".
  public var title: LocalizedStringResource {
    switch card {
    case .funnel: L10n.cardStaleTitleFunnel
    case .movers: L10n.cardStaleTitleMovers
    case .model: L10n.cardStaleTitleModel
    }
  }

  /// The sheet's title: "Funnel not updated".
  public var sheetTitle: LocalizedStringResource {
    switch card {
    case .funnel: L10n.cardStaleSheetFunnel
    case .movers: L10n.cardStaleSheetMovers
    case .model: L10n.cardStaleSheetModel
    }
  }

  /// The strip's line: "Showing 13:02 · the rest of the screen is live", or "The rest of the
  /// screen is live" without data.
  public var line: LocalizedStringResource {
    shownAt.map { L10n.cardStaleShowingLive(ClockText.minutes($0)) } ?? L10n.cardStaleRestLive
  }

  /// The sheet's tile: when the shown data is from ("13:02", "—" without any).
  public var shownText: String { shownAt.map(ClockText.minutes) ?? String(localized: L10n.cardStaleNone) }

  /// The line once an Ask again got no answer.
  public static var stillFailing: LocalizedStringResource { L10n.cardStaleStillFailing }

  /// Labels the strip and its sheet show.
  public static var askAgain: LocalizedStringResource { L10n.cardStaleAskAgain }
  public static var updated: LocalizedStringResource { L10n.cardStaleUpdated }
  public static var updatedLine: LocalizedStringResource { L10n.cardStaleUpdatedLine }
  public static var reason: LocalizedStringResource { L10n.cardStaleReason }
  public static var showingLabel: LocalizedStringResource { L10n.cardStaleShowingLabel }
}

/// A read started by a press (Try now, Ask again), given at most `ReadFailures.tryLimitSeconds`: a
/// spinner never turns on and on.
public enum ManualRead {
  /// Runs `read` for at most `ReadFailures.tryLimitSeconds`; true when it finished in time. One
  /// still on its way then is cancelled.
  @MainActor
  public static func limited(_ read: @escaping @MainActor @Sendable () async -> Void) async -> Bool {
    await withTaskGroup(of: Bool.self) { group in
      group.addTask {
        await read()
        return true
      }
      group.addTask {
        try? await Task.sleep(for: .seconds(ReadFailures.tryLimitSeconds))
        return false
      }
      let first = await group.next() ?? false
      group.cancelAll()
      return first
    }
  }
}
