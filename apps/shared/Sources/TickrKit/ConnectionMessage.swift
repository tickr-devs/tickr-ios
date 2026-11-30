import Foundation

/// What this device is called in the connection card's title ("No internet on this iPhone").
public enum ConnectionDevice: Sendable {
  case iPhone, iPad, mac
}

/// The words of the connection card (board ConnCard, mockup v210): a title that names the cause,
/// one line with an honest countdown to the next read (the app's own pace, or the wait the bot
/// asked for; never a fixed "every 3 s"), one action, and the details in plain words. Calm in
/// every case: the health dot and the headline already say the bot cannot be trusted, and
/// commands are off.
public struct ConnectionMessage: Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    /// Nothing answers at the bot's address (`ConnectionCause.noAnswer`).
    case noAnswer
    /// The bot asked to wait (`ConnectionCause.wait`): Try now waits for the end of it.
    case wait
    /// No network on this device: no action, it connects again by itself.
    case offline
    /// This device's sign-in ended: the action signs in.
    case signedOut
    /// Not signed in yet: the sign-in screen stands in front, nothing to do here.
    case notConfigured
    /// The API answers, but the bot has written no status.
    case noBotStatus
  }

  /// What the card's one button does.
  public enum Action: Equatable, Sendable {
    /// Reads /status now.
    case tryNow
    /// Opens the sign-in.
    case signIn
  }

  /// One row of the details: a label and its value in plain words.
  public struct Detail: Equatable, Sendable {
    public let label: LocalizedStringResource
    public let value: String
    /// The value is an address, drawn in mono.
    public let mono: Bool
  }

  public let kind: Kind
  public let title: LocalizedStringResource
  /// When the app reads again (the countdown's end); nil when the line has no countdown.
  public let nextTry: Date?
  /// This device's time of the last answered read; nil when none answered since the app opened.
  public let lastAnswer: Date?
  /// Why the reads fail, in plain words (no API code): the details' Reason row.
  public let reason: String?

  init(
    kind: Kind, title: LocalizedStringResource, nextTry: Date? = nil, lastAnswer: Date? = nil, reason: String? = nil
  ) {
    self.kind = kind
    self.title = title
    self.nextTry = nextTry
    self.lastAnswer = lastAnswer
    self.reason = reason
  }

  /// Whole seconds from `now` to the next read, none below zero.
  func secondsLeft(now: Date) -> Int? {
    nextTry.map { max(0, Int($0.timeIntervalSince(now).rounded(.up))) }
  }

  /// The line under the title at `now`, its countdown included.
  public func line(now: Date) -> LocalizedStringResource {
    let left = secondsLeft(now: now)
    switch kind {
    case .noAnswer:
      guard let left, left > 0 else { return L10n.connectionNoAnswerNow }
      return L10n.connectionNoAnswerIn(ConnectionCountdown.text(seconds: left))
    case .wait:
      guard let left, left > 0 else { return L10n.connectionWaitNow }
      return L10n.connectionWaitIn(ConnectionCountdown.text(seconds: left))
    case .offline: return L10n.connectionOfflineBody
    case .signedOut: return L10n.connectionSignedOutBody
    case .notConfigured: return L10n.connectionNotConfiguredBody
    case .noBotStatus: return L10n.connectionNoBotStatusBody
    }
  }

  /// The card's one button; nil when nothing helps (no network: it connects by itself).
  public var action: Action? {
    switch kind {
    case .noAnswer, .wait, .noBotStatus: .tryNow
    case .signedOut: .signIn
    case .offline, .notConfigured: nil
    }
  }

  /// Whether Try now may read at `now`: not before the end of a wait the bot asked for.
  public func canTry(now: Date) -> Bool {
    guard kind == .wait, let left = secondsLeft(now: now) else { return true }
    return left == 0
  }

  /// The details at `now` for the bot at `address`; none when the line says it all (no network,
  /// an ended sign-in), and then the card has no Details link.
  public func details(address: String, now: Date) -> [Detail] {
    switch kind {
    case .noAnswer, .wait:
      let last = lastAnswer.map(ClockText.seconds) ?? String(localized: L10n.connectionNoAnswerYet)
      let next = secondsLeft(now: now).map { left in
        String(localized: left > 0 ? L10n.connectionNextIn(ConnectionCountdown.text(seconds: left)) : L10n.connectionNextNow)
      }
      return [
        Detail(label: L10n.connectionAddressLabel, value: address, mono: true),
        Detail(label: L10n.connectionLastAnswerLabel, value: last, mono: false),
      ] + (reason.map { [Detail(label: L10n.connectionReasonLabel, value: $0, mono: false)] } ?? [])
        + (next.map { [Detail(label: L10n.connectionNextLabel, value: $0, mono: false)] } ?? [])
        + [Detail(label: L10n.connectionBotLabel, value: String(localized: L10n.connectionBotValue), mono: false)]
    case .noBotStatus:
      return [Detail(label: L10n.connectionAddressLabel, value: address, mono: true)]
        + (reason.map { [Detail(label: L10n.connectionReasonLabel, value: $0, mono: false)] } ?? [])
    case .offline, .signedOut, .notConfigured:
      return []
    }
  }

  /// Labels the card's views show.
  public static var tryNow: LocalizedStringResource { L10n.connectionTryNow }
  public static var trying: LocalizedStringResource { L10n.connectionTrying }
  public static var signIn: LocalizedStringResource { L10n.connectionSignIn }
  public static var detailsLabel: LocalizedStringResource { L10n.connectionDetails }
  public static var detailsTitle: LocalizedStringResource { L10n.connectionDetailsTitle }
  /// A card's calm placeholder while the link is down.
  public static var waiting: LocalizedStringResource { L10n.connectionWaiting }
}

/// A time left as the connection card counts it down: "45 s", "2 min 14 s", "1 h 5 min".
public enum ConnectionCountdown {
  public static func text(seconds: Int) -> String {
    let seconds = max(0, seconds)
    let minutes = seconds / Elapsed.secondsPerMinute
    guard minutes > 0 else { return String(localized: L10n.connectionCountdownSeconds(seconds)) }
    let hours = minutes / Elapsed.minutesPerHour
    guard hours > 0 else {
      return String(localized: L10n.connectionCountdownMinutes(minutes, seconds % Elapsed.secondsPerMinute))
    }
    return String(localized: L10n.connectionCountdownHours(hours, minutes % Elapsed.minutesPerHour))
  }
}
