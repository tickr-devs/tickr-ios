import Foundation

/// Which money limit waits for the owner's confirmation, for the trading mode card's words.
public enum LiveLimitChange: Hashable, Sendable {
  /// The most a day may lose, in dollars.
  case dailyLoss(Decimal)
  /// The most one position may be worth, in dollars.
  case position(Decimal)
  /// Another limit, several, or one the bot did not name.
  case other

  /// Settings keys of the two limits the card names with their amount.
  static let dailyLossKey = "risk.max_daily_loss_usd"
  static let positionKey = "risk.position_notional_cap_usd"

  /// `offer`: what the bot asks to confirm; nil before it was read.
  public init(_ offer: LiveIntentV1?) {
    let limits = offer?.confirms == .nextLimits ? offer?.nextLimits : offer?.limits
    switch (offer?.changed, limits) {
    case ([Self.dailyLossKey]?, let limits?): self = .dailyLoss(limits.maxDailyLossUsd.value)
    case ([Self.positionKey]?, let limits?): self = .position(limits.positionNotionalCapUsd.value)
    default: self = .other
    }
  }

  /// The changed limit in dollars; nil when none is named.
  public var dollars: Decimal? {
    switch self {
    case .dailyLoss(let limit), .position(let limit): limit
    case .other: nil
    }
  }
}

extension LiveText {
  /// "tomorrow, 04:00 ET", a later day's "Mon 04:00 ET", or "the next trading day" when the bot does
  /// not know its start. `now`: the bot's clock.
  public static func nextDay(_ start: Date?, now: Date) -> String {
    guard let start else { return String(localized: nextTradingDay) }
    let time = isTomorrow(start, now: now) ? tomorrowAt(ClockText.minutes(start)) : easternTime(BotRun.weekdayTime(start))
    return String(localized: time)
  }

  /// The title over a limit of the next day.
  public static func nextTitle(_ start: Date?, now: Date) -> LocalizedStringResource {
    if let start, isTomorrow(start, now: now) { nextTomorrowTitle } else { nextLaterTitle }
  }

  /// Whether `start` is on New York's day after `now`'s.
  private static func isTomorrow(_ start: Date, now: Date) -> Bool {
    let days = WireDate.newYork
    return days.date(byAdding: .day, value: 1, to: now).map { days.isDate(start, inSameDayAs: $0) } ?? false
  }
}
