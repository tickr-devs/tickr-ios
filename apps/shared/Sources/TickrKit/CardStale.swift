import Foundation

/// When a data card's own read last answered, whether the latest one failed, and when the next is
/// due (board CardStale). A model keeps one per card it reads on its own (the funnel, the fast
/// movers, the model's watched symbols), so the card can say how old what it shows is.
public struct CardRead: Equatable, Sendable {
  /// When the data the card shows was read; nil before a read of the shown day answered.
  public private(set) var readAt: Date?
  /// The latest read's failure as the API client describes it; nil once one answers.
  public private(set) var failure: String?
  /// When the next automatic read is due, as the model's poll plans it.
  public var nextRead: Date?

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

  /// What the card's strip says, or nil while its reads answer. `hasData`: the card still shows
  /// something it read.
  public func stale(_ card: CardStale.Card, hasData: Bool) -> CardStale? {
    failure.map { CardStale(card, shownAt: hasData ? readAt : nil, nextTry: nextRead, detail: $0) }
  }
}

/// A data card whose own read failed while the link to the bot is up (board CardStale): one amber
/// strip at the card's bottom says what could not be updated, how old the shown data is and when
/// the next try is, and opens a sheet with the reason and Try again. While the link itself is
/// down the connection capsule speaks for every card instead.
public struct CardStale: Equatable, Sendable {
  /// The cards that read on their own (Today and Positions come with /status, whose failure is the
  /// link's).
  public enum Card: Equatable, Sendable {
    case funnel, movers, model
  }

  public let card: Card
  /// When the data the card still shows was read; nil when it shows none.
  public let shownAt: Date?
  /// When the next automatic read is due; nil when none is planned.
  public let nextTry: Date?
  /// The failure as the API client describes it: only behind "Show technical details".
  public let detail: String

  public init(_ card: Card, shownAt: Date?, nextTry: Date?, detail: String) {
    self.card = card
    self.shownAt = shownAt
    self.nextTry = nextTry
    self.detail = detail
  }

  /// The strip's title: "Couldn't update the funnel" over old data, "Couldn't load the funnel"
  /// without any.
  public var title: LocalizedStringResource {
    switch (card, shownAt != nil) {
    case (.funnel, true): L10n.cardStaleUpdateFunnel
    case (.funnel, false): L10n.cardStaleLoadFunnel
    case (.movers, true): L10n.cardStaleUpdateMovers
    case (.movers, false): L10n.cardStaleLoadMovers
    case (.model, true): L10n.cardStaleUpdateModel
    case (.model, false): L10n.cardStaleLoadModel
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

  /// Whole seconds to the next try at `now`, never below zero; nil when none is planned.
  public func secondsLeft(now: Date) -> Int? {
    nextTry.map { max(0, Int($0.timeIntervalSince(now).rounded(.up))) }
  }

  /// "30 s", or "now" once it is due; nil when no try is planned.
  public func nextTryText(now: Date) -> String? {
    secondsLeft(now: now).map { $0 > 0 ? ConnectionCountdown.text(seconds: $0) : String(localized: L10n.cardStaleNow) }
  }

  /// The strip's line: "Showing 13:02 · next try in 30 s", or "No data yet today · next try in
  /// 30 s" without data.
  public func line(now: Date) -> LocalizedStringResource {
    let next = nextTryText(now: now)
    switch (shownAt, next) {
    case (let shown?, let next?): return L10n.cardStaleShowingNext(ClockText.minutes(shown), next)
    case (let shown?, nil): return L10n.cardStaleShowing(ClockText.minutes(shown))
    case (nil, let next?): return L10n.cardStaleNoDataNext(next)
    case (nil, nil): return L10n.cardStaleNoData
    }
  }

  /// The sheet's tiles: when the shown data is from ("13:02", "—" without any), and the next try
  /// ("30 s").
  public var shownText: String { shownAt.map(ClockText.minutes) ?? String(localized: L10n.cardStaleNone) }

  /// The line once a Try again got no answer: "Still couldn't update it. Next automatic try in
  /// 30 s."
  public func stillFailing(now: Date) -> LocalizedStringResource {
    secondsLeft(now: now).map { L10n.cardStaleStillFailingIn(ConnectionCountdown.text(seconds: $0)) }
      ?? L10n.cardStaleStillFailing
  }

  /// Labels the strip and its sheet show.
  public static var retry: LocalizedStringResource { L10n.cardStaleRetry }
  public static var tryAgain: LocalizedStringResource { L10n.cardStaleTryAgain }
  public static var updated: LocalizedStringResource { L10n.cardStaleUpdated }
  public static var updatedLine: LocalizedStringResource { L10n.cardStaleUpdatedLine }
  public static var reason: LocalizedStringResource { L10n.cardStaleReason }
  public static var showingLabel: LocalizedStringResource { L10n.cardStaleShowingLabel }
  public static var nextTryLabel: LocalizedStringResource { L10n.cardStaleNextTryLabel }
}

/// A read started by a press (Try now, Retry), given at most `ReadFailures.tryLimitSeconds`: a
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
