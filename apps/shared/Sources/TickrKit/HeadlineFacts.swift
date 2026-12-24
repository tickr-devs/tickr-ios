import Foundation

/// The facts beside the status headline (mockup v108): how long until the bot's trading day
/// starts or ends, and whether the bot may enter. Pure, so both apps and the tests share them.

/// How long until the bot's trading day starts or ends, from the bot's `/jobs` `day_boundary`:
/// the bot names the next edge and its kind, and the apps only count to it, written as a weekday
/// and time once a start is a day or more away ("Trading starts Mon 04:00"). Nil when the bot
/// sends none (the calendar could not answer, an older bot) or the edge has passed before the next
/// read: nothing is guessed from the clock.
public struct SessionCountdown: Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    /// Before the day starts, less than a day away: "Trading starts in 9 h 25 m".
    case opens
    /// A day or more before the day starts: "Trading starts Mon 04:00".
    case opensOn
    /// Inside the bot's trading day: "Trading ends in 42 m".
    case closes
  }

  public let kind: Kind
  /// Whole minutes left, rounded up: "1 m" until the very moment, never "0 m".
  public let minutes: Int
  /// The moment counted to: the day's start or end.
  public let at: Date

  /// Seconds in a minute, minutes in an hour, and minutes in a day: from a day away the open is
  /// written as its weekday and time, not as a count of hours.
  static let secondsPerMinute: Double = 60
  static let minutesPerHour = 60
  static let minutesPerDay = 1440

  public init(kind: Kind, minutes: Int, at: Date) {
    self.kind = kind
    self.minutes = minutes
    self.at = at
  }

  /// The countdown at `now` (on the bot's clock) to the bot's `boundary`; nil without one or once
  /// it has passed.
  public static func make(boundary: DayBoundaryV1?, now: Date) -> SessionCountdown? {
    guard let boundary, boundary.at.date > now else { return nil }
    let minutes = wholeMinutes(boundary.at.date.timeIntervalSince(now))
    switch boundary.kind {
    case .closes: return SessionCountdown(kind: .closes, minutes: minutes, at: boundary.at.date)
    case .opens:
      return SessionCountdown(kind: minutes >= minutesPerDay ? .opensOn : .opens, minutes: minutes, at: boundary.at.date)
    }
  }

  private static func wholeMinutes(_ seconds: TimeInterval) -> Int {
    Int((seconds / secondsPerMinute).rounded(.up))
  }

  /// "Trading starts in", "Trading starts" or "Trading ends in", in the person's language.
  public var label: String {
    switch kind {
    case .opens: String(localized: L10n.countdownOpensIn)
    case .opensOn: String(localized: L10n.countdownOpensOn)
    case .closes: String(localized: L10n.countdownClosesIn)
    }
  }

  /// The time left, "9 h 25 m" or "42 m" under an hour; a day or more away, the start's weekday
  /// and New York time, "Mon 04:00".
  public func value(locale: Locale = .autoupdatingCurrent) -> String {
    if kind == .opensOn {
      var weekday = Date.FormatStyle.dateTime.weekday(.abbreviated).locale(locale)
      weekday.timeZone = WireDate.newYork.timeZone
      return String(localized: L10n.countdownWeekdayTime(at.formatted(weekday), ClockText.minutes(at)))
    }
    let hours = minutes / Self.minutesPerHour
    let rest = minutes % Self.minutesPerHour
    return String(localized: hours > 0 ? L10n.countdownHoursMinutes(hours, rest) : L10n.countdownMinutes(rest))
  }
}

/// Whether the bot may enter now, as the badge beside the headline says it: the operator's entry
/// stop first (entries paused), then a trading gate closed in config, then the bot's own block: one
/// that needs a look (blocked) or an ordinary one that passes by itself (no new entries).
public enum EntryGate: Equatable, Sendable {
  case open, waiting, paused, blocked, closed

  /// The gate of `status`; nil without a status, and under an alarm headline, which takes the
  /// whole row and says what is wrong itself, and while the bot starts.
  public static func make(_ status: StatusV1?, headline: Headline) -> EntryGate? {
    // An alarm, or the bot stopped or off by its schedule: the last status's gate is not the bot's now.
    guard let status, headline.severity != .alarm, !headline.calm, !headline.botDown else { return nil }
    // A starting bot takes no entry yet whatever the operator's pause: the headline says it starts.
    guard status.entryBlock.map({ BlockCode(rawValue: $0.cause) }) != .botStarting else { return nil }
    if status.entryStop { return .paused }
    guard status.tradingGate.open else { return .closed }
    return status.entryBlock.map { $0.attention ? .blocked : .waiting } ?? .open
  }

  /// The badge's words.
  public var title: LocalizedStringResource {
    switch self {
    case .open: L10n.gateOpen
    case .waiting: L10n.gateWaiting
    case .paused: L10n.gatePaused
    case .blocked: L10n.gateBlocked
    case .closed: L10n.gateClosed
    }
  }
}

/// How far the removal of the broker key the bot trades with is, by the trading gate's cause.
enum KeyRemoval: Equatable, Sendable {
  /// The key goes once every trade has closed, or now.
  case waiting
  /// No key is connected.
  case done

  /// The value of `credentials_changing` that names the change (`BrokerChangeKind`); no sentence shows it.
  private static let changeParam = "change"

  /// Nil when no key is being taken out: a new key being entered closes the gate too.
  static func make(_ gate: Gate) -> KeyRemoval? {
    guard !gate.open else { return nil }
    switch GateReason(rawValue: gate.code) {
    case .noBrokerKey: return .done
    case .credentialsChanging:
      switch gate.params[changeParam].flatMap(BrokerChangeKind.init(rawValue:)) {
      case .removeWhenFlat, .removeNow: return .waiting
      default: return nil
      }
    default: return nil
    }
  }
}
