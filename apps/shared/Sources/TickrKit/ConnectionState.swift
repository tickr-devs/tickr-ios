import Foundation

/// Why the reads of /status fail, in the four ways the connection card says it (board ConnCard).
public enum ConnectionCause: Equatable, Sendable {
  /// Nothing answers at the bot's address, or it answers with a failure.
  case noAnswer
  /// The bot asked to wait until `until` (this device's clock) before the next request: a budget
  /// it named the end of (`Retry-After`).
  case wait(until: Date)
  /// This device has no network: it connects again by itself.
  case offline
  /// The bot no longer takes this device's sign-in: the owner signs in again.
  case signedOut
}

/// Why the last read of /status failed. The apps say it in plain words by its `cause` and show
/// the readable `reason` only under "Details", never an API code.
public struct ReadFailure: Equatable, Sendable {
  /// The failure as the API client describes it, in the person's language.
  public let detail: String
  /// The failure in plain words, without the API's status or code: the details' Reason row.
  public let reason: String
  public let cause: ConnectionCause

  /// The longest wait taken from the bot's `Retry-After`, in seconds: its longest failed-check
  /// window (tickr-bot config/bot.toml `remote_auth_window_seconds` and
  /// `remote_pair_window_seconds`, both 600). A longer value is no budget the bot keeps, so the app
  /// reads again after this long rather than going quiet for it.
  public static let longestWaitSeconds = 600

  public init(detail: String, reason: String? = nil, cause: ConnectionCause = .noAnswer) {
    self.detail = detail
    self.reason = reason ?? detail
    self.cause = cause
  }

  /// The failure of a read made at `now`, or nil for a cancelled one: whoever cancelled it has
  /// moved on, and the failure seen before stays (`ReadFailure(error, at: now) ?? old`).
  public init?(_ error: Error, at now: Date = .now) {
    guard let detail = ErrorText.describe(error) else { return nil }
    self.init(detail: detail, reason: ErrorText.cause(error), cause: Self.cause(of: error, at: now))
  }

  /// Which of the card's four ways `error` is.
  static func cause(of error: Error, at now: Date) -> ConnectionCause {
    switch error {
    case APIError.offline: return .offline
    case APIError.limited(_, let seconds): return wait(seconds, from: now)
    // Only a sign-in that is gone: a 401 alone may be an access token that ran out a moment early,
    // which the session renews before the next read (`BotSession.rejected`).
    case BotSessionError.signInAgain: return .signedOut
    case BotSessionError.unavailable(_, let seconds?): return wait(seconds, from: now)
    default: return .noAnswer
    }
  }

  /// A wait of `seconds` from `now`, at most `longestWaitSeconds`.
  static func wait(_ seconds: Int, from now: Date) -> ConnectionCause {
    .wait(until: now.addingTimeInterval(TimeInterval(capped(seconds))))
  }

  /// The seconds to wait for a `Retry-After` of `seconds`: at most `longestWaitSeconds`.
  static func capped(_ seconds: Int) -> Int { min(seconds, longestWaitSeconds) }

  /// Seconds before the next read: `poll`, or until the end of a wait the bot asked for.
  public func pause(poll: Double, now: Date) -> Double {
    guard case .wait(let until) = cause else { return poll }
    return max(poll, until.timeIntervalSince(now))
  }
}

/// The failures of the /status reads in a row, and the one the apps show. A single read that
/// nothing answers between answered ones (a Wi-Fi hiccup, the API busy for a moment) says nothing
/// about the link, and showing it flashed "Can't reach" over a running bot: such a failure is
/// shown once `shownAfter` reads in a row failed, or at once when no read has answered yet. A wait
/// the bot asked for, no network or an ended sign-in is no hiccup and shows at once. Both apps
/// keep their failure here, so both say the same.
public struct ReadFailures: Equatable, Sendable {
  /// Failed reads in a row before the apps say the bot can't be reached: one more poll (a few
  /// seconds) to tell a hiccup from an outage.
  public static let shownAfter = 2
  /// Seconds an answer may take before the apps say the bot's server is slow (board ConnState).
  public static let slowSeconds = 5.0
  /// Seconds without an answer after which the server is said not to answer (rather than the
  /// app reconnecting), and the reads slow down to `quietPollSeconds` (board ConnState).
  public static let quietAfterSeconds = 60.0
  /// Seconds between reads once the server has not answered for `quietAfterSeconds`: a server
  /// that is down gets one read every half minute from each app, not one per poll.
  public static let quietPollSeconds = 30.0
  /// Seconds a Try now waits for its read before it says there is still no answer.
  public static let tryLimitSeconds = 10.0

  /// The failure the apps show, or nil while the link is taken as up.
  public private(set) var shown: ReadFailure?
  /// Reads failed since the last answer.
  public private(set) var inRow = 0
  /// This device's time of the first failed read since the last answer.
  public private(set) var failingSince: Date?
  /// Seconds the last answered read took.
  public private(set) var answerSeconds: Double?
  /// A send has been lost since the last answered read (`lostSend`).
  private var sendLost = false

  public init() {}

  /// A read answered after `seconds`: the link is up.
  public mutating func answered(seconds: Double? = nil) {
    shown = nil
    inRow = 0
    failingSince = nil
    sendLost = false
    answerSeconds = seconds
  }

  /// A read made at `now` failed with `error`; `hadAnswer`: an earlier read answered, so there is
  /// last known data to keep showing meanwhile. A cancelled read counts for nothing.
  public mutating func failed(_ error: Error, hadAnswer: Bool, at now: Date = .now) {
    guard let failure = ReadFailure(error, at: now) else { return }
    failed(failure, hadAnswer: hadAnswer, at: now)
  }

  public mutating func failed(_ failure: ReadFailure, hadAnswer: Bool, at now: Date = .now) {
    inRow += 1
    if failingSince == nil { failingSince = now }
    if !hadAnswer || inRow >= Self.shownAfter || failure.cause != .noAnswer { shown = failure }
  }

  /// Whether the reads have failed for `quietAfterSeconds` or longer at `now`.
  public func quiet(now: Date) -> Bool {
    failingSince.map { now.timeIntervalSince($0) >= Self.quietAfterSeconds } ?? false
  }

  /// A command, or Start, came back without a usable answer (`CommandSendOutcome.lostTheLink`). Until a
  /// read answers, a failed one is then no hiccup.
  public mutating func lostSend() { sendLost = true }

  /// Whether commands rest although no failure shows yet: a send and a read after the last answered
  /// read both failed. One failed read alone is taken for a hiccup; both together are the link.
  public var restsCommands: Bool { inRow > 0 && sendLost }

  /// Whether the last answer took longer than `slowSeconds`.
  public var slow: Bool { (answerSeconds ?? 0) > Self.slowSeconds }

  /// Seconds before the next read of /status: `poll`, longer while the bot asked to wait, and at
  /// least `quietPollSeconds` once the server has not answered for `quietAfterSeconds`.
  public func pause(poll: Double, now: Date) -> Double {
    let pause = shown?.pause(poll: poll, now: now) ?? poll
    guard shown?.cause == .noAnswer, quiet(now: now) else { return pause }
    return max(pause, Self.quietPollSeconds)
  }
}

extension ReadFailure {
  /// A Try now that got no answer within `ReadFailures.tryLimitSeconds`: nothing answers.
  public static var tryTimedOut: ReadFailure {
    ReadFailure(detail: String(localized: L10n.connectionTryTimeout(Int(ReadFailures.tryLimitSeconds))))
  }
}

/// What the connection words need to know besides the state: the reads' record, when the app
/// reads next, the bot's address and this device.
public struct LinkFacts: Sendable {
  public let reads: ReadFailures
  /// When the app reads /status next (this device's clock).
  public let nextRead: Date?
  /// The bot's address as the words name it ("api.tickr.bot").
  public let host: String
  public let device: ConnectionDevice

  public init(reads: ReadFailures, nextRead: Date?, host: String, device: ConnectionDevice) {
    self.reads = reads
    self.nextRead = nextRead
    self.host = host
    self.device = device
  }
}

/// What the apps say about their link to the bot's API, from the last /status read. Every screen
/// takes it from here, so all of them say the same: never a screen replaced by an error, but the
/// last known data under a banner that names it as such, or a designed empty state when nothing
/// was ever read.
public enum ConnectionState: Equatable, Sendable {
  /// No address to read from yet (the phone before its first pairing).
  case notConfigured
  /// The first read is on its way: nothing to show, nothing failed.
  case connecting
  /// The last read answered.
  case connected
  /// The API answers, but the bot has written no usable status (`unavailable_cause`).
  case noBotStatus(cause: String)
  /// The last read failed after an earlier one answered at `lastSuccess` (this device's clock):
  /// what the screens show is the last known data.
  case stale(lastSuccess: Date, failure: ReadFailure)
  /// No read has answered since the app opened or the address changed: there is no data.
  case neverConnected(failure: ReadFailure)

  /// The state of a link that is `configured`, whose last read failed with `failure` (nil: it
  /// answered), whose last answer is `response` and whose last good read was at `lastSuccess`.
  public static func make(
    configured: Bool, response: StatusResponseV1?, failure: ReadFailure?, lastSuccess: Date?
  ) -> ConnectionState {
    guard configured else { return .notConfigured }
    if let failure {
      guard let lastSuccess, response != nil else { return .neverConnected(failure: failure) }
      return .stale(lastSuccess: lastSuccess, failure: failure)
    }
    guard let response else { return .connecting }
    guard response.status != nil else {
      return .noBotStatus(cause: response.unavailableCauseText ?? response.summary)
    }
    return .connected
  }

  /// Whether the screens' data is the last known rather than current: commands that need a live
  /// bot stay off, and the banner says so.
  public var isLastKnown: Bool {
    if case .stale = self { return true }
    return false
  }

  /// Whether there is nothing to show yet: the screen's card area shows an empty state.
  public var hasNoData: Bool {
    switch self {
    case .notConfigured, .noBotStatus, .neverConnected: return true
    case .connecting, .connected, .stale: return false
    }
  }

  /// No read has answered and the last one failed: every card has nothing true to show, so it
  /// shows its outline (`ReadFailureContext.noData`), never zeros or "nothing today".
  public var isNeverConnected: Bool {
    if case .neverConnected = self { return true }
    return false
  }

  /// The failure behind the state, if any.
  public var failure: ReadFailure? {
    switch self {
    case .stale(_, let failure), .neverConnected(let failure): return failure
    case .notConfigured, .connecting, .connected, .noBotStatus: return nil
    }
  }

  /// What the apps say about the link (board ConnState), or nil while it is fine (or still
  /// connecting); `response` is the last answer, for what the bot said of its stops then.
  public func message(_ facts: LinkFacts, response: StatusResponseV1?, now: Date) -> ConnectionMessage? {
    let safety = ConnectionMessage.Safety(response?.status)
    switch self {
    case .connecting:
      return nil
    case .connected:
      guard facts.reads.slow else { return nil }
      return ConnectionMessage(kind: .slow, facts: facts, safety: safety)
    case .notConfigured:
      return ConnectionMessage(kind: .notConfigured, facts: facts, safety: .unknown)
    case .noBotStatus(let cause):
      return ConnectionMessage(kind: .noBotStatus, facts: facts, safety: .unknown, reason: cause)
    case .stale(let lastSuccess, let failure):
      return Self.message(failure, lastAnswer: lastSuccess, facts: facts, safety: safety, now: now)
    case .neverConnected(let failure):
      return Self.message(failure, lastAnswer: nil, facts: facts, safety: .unknown, now: now)
    }
  }

  private static func message(
    _ failure: ReadFailure, lastAnswer: Date?, facts: LinkFacts, safety: ConnectionMessage.Safety, now: Date
  ) -> ConnectionMessage {
    let kind: ConnectionMessage.Kind
    var nextTry = facts.nextRead
    switch failure.cause {
    case .noAnswer: kind = facts.reads.quiet(now: now) ? .notAnswering : .reconnecting
    case .wait(let until):
      kind = .wait
      nextTry = until
    case .offline: kind = .offline
    case .signedOut: kind = .signedOut
    }
    return ConnectionMessage(kind: kind, facts: facts, safety: safety, nextTry: nextTry, lastAnswer: lastAnswer,
      reason: failure.reason)
  }
}
