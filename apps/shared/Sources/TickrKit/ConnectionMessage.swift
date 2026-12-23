import Foundation

/// What this device is called in the connection words ("Your iPhone is offline"): its product
/// name.
public enum ConnectionDevice: Sendable {
  case iPhone, iPad, mac

  /// "iPhone", "iPad", "Mac".
  var productName: String { String(localized: L10n.connectionProductName(self)) }
}

/// The words about the link to the bot (board ConnState, mockup v302): one state named in plain
/// words, the same everywhere (the iPhone's header title, the iPad's and the Mac's
/// status line, the Connection sheet or popover), with an honest countdown to the next read (the
/// app's own pace, or the wait the bot asked for), the chain from this device to the broker, and
/// whether the trades are safe as the last answer told it. Never an API code: the raw failure
/// only behind "Show technical details".
public struct ConnectionMessage: Equatable, Sendable {
  public enum Kind: Equatable, Sendable {
    /// Reads fail, for less than `ReadFailures.quietAfterSeconds`: the app reconnects by itself.
    case reconnecting
    /// The reads answer, but the last one took longer than `ReadFailures.slowSeconds`.
    case slow
    /// No answer for `ReadFailures.quietAfterSeconds` or longer: the app reads every
    /// `ReadFailures.quietPollSeconds`.
    case notAnswering
    /// No network on this device: it connects again by itself.
    case offline
    /// The bot asked to wait (`ConnectionCause.wait`): Try now is hidden until the end of it.
    case wait
    /// This device's sign-in ended: the action signs in.
    case signedOut
    /// Not signed in yet: the sign-in screen stands in front.
    case notConfigured
    /// The API answers, but the bot has written no status.
    case noBotStatus
  }

  /// What the sheet's one button does.
  public enum Action: Equatable, Sendable {
    /// Reads /status now.
    case tryNow
    /// Opens the sign-in.
    case signIn
  }

  /// What the last answer said of the trades: every position protected by a broker stop (or none
  /// open), at least one without, or no answer to say it.
  public enum Safety: Equatable, Sendable {
    case protected(positions: Int)
    case unprotected
    case unknown

    init(_ status: StatusV1?) {
      guard let status else {
        self = .unknown
        return
      }
      let positions = status.positions
      self = positions.allSatisfy { $0.stop.state.isProtected } ? .protected(positions: positions.count) : .unprotected
    }
  }

  /// How one link of the chain stands: its badge.
  public enum Health: Equatable, Sendable {
    case ok, warning, failing, unknown
  }

  /// One node of the chain This iPhone → api.tickr.bot → Bot → Broker.
  public struct Node: Equatable, Sendable {
    public let symbol: String
    public let name: String
    public let value: String
    public let health: Health
  }

  /// SF Symbols of the chain's nodes.
  static let deviceSymbols: [ConnectionDevice: String] = [.iPhone: "iphone", .iPad: "ipad", .mac: "laptopcomputer"]
  static let serverSymbol = "server.rack"
  static let botSymbol = "cpu"
  static let brokerSymbol = "building.columns"

  public let kind: Kind
  public let device: ConnectionDevice
  /// The bot's address ("api.tickr.bot").
  public let host: String
  /// When the app reads again (the countdown's end); nil when nothing counts down.
  public let nextTry: Date?
  /// This device's time of the last answered read; nil when none answered since the app opened.
  public let lastAnswer: Date?
  /// Reads failed since the last answer.
  public let tries: Int
  /// Seconds the last answer took (the slow state's figure).
  public let answerSeconds: Double?
  /// Why the reads fail, as the API client says it: only behind "Show technical details".
  public let reason: String?
  public let safety: Safety

  init(
    kind: Kind, facts: LinkFacts, safety: Safety, nextTry: Date? = nil, lastAnswer: Date? = nil, reason: String? = nil
  ) {
    self.kind = kind
    device = facts.device
    host = facts.host
    self.nextTry = kind == .slow ? nil : nextTry ?? facts.nextRead
    self.lastAnswer = lastAnswer
    tries = facts.reads.inRow
    answerSeconds = facts.reads.answerSeconds
    self.reason = reason
    self.safety = safety
  }

  /// Whole seconds from `now` to the next read, none below zero.
  public func secondsLeft(now: Date) -> Int? {
    nextTry.map { max(0, Int($0.timeIntervalSince(now).rounded(.up))) }
  }

  /// The state in a word or two: the header title's and the status line's where no better words fit.
  public var word: LocalizedStringResource {
    switch kind {
    case .reconnecting: L10n.connectionWordReconnecting
    case .slow: L10n.connectionWordSlow
    case .notAnswering: L10n.connectionWordNotAnswering
    case .offline: L10n.connectionWordOffline
    case .wait: L10n.connectionWordWait
    case .signedOut: L10n.connectionWordSignedOut
    case .notConfigured: L10n.connectionWordNotConfigured
    case .noBotStatus: L10n.connectionWordNoBotStatus
    }
  }

  /// The header's title (board PSockConn, variant D): "Connecting…" while the app reconnects by
  /// itself, "No connection" once the bot stops answering, else the state's word.
  public var headerTitle: LocalizedStringResource {
    switch kind {
    case .reconnecting, .slow: L10n.connectionHeaderConnecting
    case .notAnswering: L10n.connectionHeaderNone
    case .offline, .wait, .signedOut, .notConfigured, .noBotStatus: word
    }
  }

  /// The line under the header's title: "showing 10:42" while it reconnects, "since 10:42 · Try
  /// now ›" once the bot stops answering (or the device is offline); nil where the title says
  /// all (a sign-in, a wait the bot asked for).
  public var headerLine: LocalizedStringResource? {
    switch kind {
    case .reconnecting, .slow:
      return lastAnswer.map { L10n.connectionHeaderShowing(ClockText.minutes($0)) }
    case .notAnswering, .offline, .noBotStatus:
      return lastAnswer.map { L10n.connectionHeaderSince(ClockText.minutes($0)) } ?? L10n.connectionHeaderTryNow
    case .wait, .signedOut, .notConfigured:
      return nil
    }
  }

  /// Whether the app is at it by itself (a spinner) rather than waiting for the operator or a
  /// time (a still dot).
  public var reconnectsItself: Bool { kind == .reconnecting || kind == .slow }

  /// The Mac's and the iPad's status line: "Reconnecting…", "No connection since 10:42", else
  /// the state's word.
  public var statusLine: LocalizedStringResource {
    switch kind {
    case .reconnecting, .slow: return L10n.connectionStatusReconnecting
    case .notAnswering:
      return lastAnswer.map { L10n.connectionStatusNoneSince(ClockText.minutes($0)) } ?? L10n.connectionHeaderNone
    case .offline, .wait, .signedOut, .notConfigured, .noBotStatus: return word
    }
  }

  /// The tone of the state: its dot, its hero and its title.
  public var health: Health {
    switch kind {
    case .reconnecting, .slow, .wait, .noBotStatus: .warning
    case .notAnswering: .failing
    case .offline, .signedOut, .notConfigured: .unknown
    }
  }

  /// The sheet's title: the state in plain words.
  public var title: LocalizedStringResource {
    switch kind {
    case .reconnecting: L10n.connectionReconnectingTitle
    case .slow: L10n.connectionSlowTitle
    case .notAnswering: L10n.connectionNotAnsweringTitle
    case .offline: L10n.connectionOfflineTitle(device)
    case .wait: L10n.connectionWaitTitle
    case .signedOut: L10n.connectionSignedOutTitle(device)
    case .notConfigured: L10n.connectionNotConfiguredTitle
    case .noBotStatus: L10n.connectionNoBotStatusTitle
    }
  }

  /// The one sentence under the title at `now`, its countdown or its times included.
  public func line(now: Date) -> LocalizedStringResource {
    switch kind {
    case .reconnecting:
      let next = secondsLeft(now: now).flatMap { $0 > 0 ? ConnectionCountdown.text(seconds: $0) : nil }
      return next.map { L10n.connectionReconnectingLine(device, $0) } ?? L10n.connectionReconnectingNow(device)
    case .slow:
      return L10n.connectionSlowLine(Self.seconds(answerSeconds ?? ReadFailures.slowSeconds))
    case .notAnswering:
      let every = ConnectionCountdown.text(seconds: Int(ReadFailures.quietPollSeconds))
      guard let lastAnswer else { return L10n.connectionNotAnsweringNever(every) }
      return L10n.connectionNotAnsweringLine(ClockText.minutes(lastAnswer),
        Elapsed.text(seconds: Int(now.timeIntervalSince(lastAnswer))), every)
    case .offline: return device == .mac ? L10n.connectionOfflineLineMac : L10n.connectionOfflineLine
    case .wait:
      guard let nextTry, nextTry > now else { return L10n.connectionWaitOver }
      return L10n.connectionWaitLine(ClockText.minutes(nextTry))
    case .signedOut: return L10n.connectionSignedOutBody
    case .notConfigured: return L10n.connectionNotConfiguredBody
    case .noBotStatus: return L10n.connectionNoBotStatusBody
    }
  }

  /// The sheet's one main button; nil when nothing helps until a time (a wait the bot asked for:
  /// the line says when) or the sign-in screen stands in front.
  public var action: Action? {
    switch kind {
    case .reconnecting, .slow, .notAnswering, .offline, .noBotStatus: .tryNow
    case .signedOut: .signIn
    case .wait, .notConfigured: nil
    }
  }

  /// The chain from this device to the broker at `now`, each node with its badge.
  public func chain(now: Date) -> [Node] {
    [
      Node(symbol: Self.deviceSymbols[device] ?? Self.serverSymbol, name: String(localized: L10n.connectionDeviceName(device)),
        value: String(localized: kind == .offline ? L10n.connectionNodeOffline : L10n.connectionNodeOnline),
        health: kind == .offline ? .failing : .ok),
      Node(symbol: Self.serverSymbol, name: host, value: String(localized: serverValue), health: serverHealth),
      Node(symbol: Self.botSymbol, name: String(localized: L10n.connectionNodeBot), value: botValue, health: botHealth),
      Node(symbol: Self.brokerSymbol, name: String(localized: L10n.connectionNodeBroker), value: String(localized: brokerValue),
        health: .unknown),
    ]
  }

  private var serverValue: LocalizedStringResource {
    switch kind {
    case .slow: L10n.connectionNodeSlow(Self.seconds(answerSeconds ?? ReadFailures.slowSeconds))
    case .reconnecting, .notAnswering: L10n.connectionNodeNoAnswer
    case .wait: L10n.connectionNodeAskedToWait
    case .noBotStatus: L10n.connectionNodeAnswers
    case .offline, .signedOut, .notConfigured: L10n.connectionNodeUnknown
    }
  }

  private var serverHealth: Health {
    switch kind {
    case .slow, .wait: .warning
    case .reconnecting, .notAnswering: .failing
    case .noBotStatus: .ok
    case .offline, .signedOut, .notConfigured: .unknown
    }
  }

  private var botValue: String {
    switch kind {
    case .slow: return String(localized: L10n.connectionNodeRunning)
    case .noBotStatus: return String(localized: L10n.connectionNodeNoStatus)
    case .reconnecting, .notAnswering, .offline, .wait, .signedOut, .notConfigured:
      return lastAnswer.map { String(localized: L10n.connectionNodeLastSeen(ClockText.minutes($0))) }
        ?? String(localized: L10n.connectionNodeUnknown)
    }
  }

  private var botHealth: Health {
    switch kind {
    case .slow: .ok
    case .noBotStatus: .failing
    case .reconnecting, .notAnswering, .offline, .wait, .signedOut, .notConfigured: .unknown
    }
  }

  private var brokerValue: LocalizedStringResource {
    switch safety {
    case .protected(let positions): positions > 0 ? L10n.connectionNodeStopsInPlace : L10n.connectionNodeNoPositions
    case .unprotected, .unknown: L10n.connectionNodeUnknown
    }
  }

  /// The "Your trades are safe" card's sentence, only when the last answer showed every position
  /// protected by a broker stop, or none open: never a claim the app did not see.
  public var safeLine: LocalizedStringResource? {
    guard case .protected(let positions) = safety else { return nil }
    return positions > 0 ? L10n.connectionSafeLine : L10n.connectionSafeLineFlat
  }

  /// The sheet's footer at `now`: tries since the last answer and the next read.
  public func footer(now: Date) -> LocalizedStringResource? {
    guard kind != .slow, kind != .notConfigured else { return nil }
    let next = secondsLeft(now: now).map { ConnectionCountdown.text(seconds: $0) }
    switch (lastAnswer, next) {
    case (let last?, let next?): return L10n.connectionFooterSinceNext(tries, ClockText.minutes(last), next)
    case (let last?, nil): return L10n.connectionFooterSince(tries, ClockText.minutes(last))
    case (nil, let next?): return L10n.connectionFooterNext(tries, next)
    case (nil, nil): return tries > 0 ? L10n.connectionFooterTries(tries) : nil
    }
  }

  /// What a Try now that got no answer says at `now`, counting down to the next automatic read.
  public func stillNoAnswer(now: Date) -> LocalizedStringResource {
    secondsLeft(now: now).map { L10n.connectionStillNoAnswerIn(ConnectionCountdown.text(seconds: $0)) }
      ?? L10n.connectionStillNoAnswer
  }

  /// "9.8 s": an answer's time to a tenth of a second.
  static func seconds(_ value: Double) -> String {
    let tenths = value.formatted(.number.precision(.fractionLength(1)).locale(Wire.numberLocale))
    return String(localized: L10n.connectionAnswerSeconds(tenths))
  }

  /// Labels the connection views show.
  public static var tryNow: LocalizedStringResource { L10n.connectionTryNow }
  public static var trying: LocalizedStringResource { L10n.connectionTrying }
  public static var connected: LocalizedStringResource { L10n.connectionConnected }
  public static var backOnline: LocalizedStringResource { L10n.connectionBackOnline }
  public static var signIn: LocalizedStringResource { L10n.connectionSignIn }
  public static var openSettings: LocalizedStringResource { L10n.connectionOpenSettings }
  public static var sheetTitle: LocalizedStringResource { L10n.connectionSheetTitle }
  public static var safeTitle: LocalizedStringResource { L10n.connectionSafeTitle }
  public static var technicalDetails: LocalizedStringResource { L10n.connectionTechnicalDetails }
  public static var detailsLabel: LocalizedStringResource { L10n.connectionDetails }
  /// A card's calm placeholder while the link is down.
  public static var waiting: LocalizedStringResource { L10n.connectionWaiting }
  /// "prices as of 12:23": what the numbers carry while the link is down; argument: the time
  /// of the last answer.
  public static func asOf(_ lastAnswer: Date) -> LocalizedStringResource {
    L10n.connectionAsOf(ClockText.minutes(lastAnswer))
  }
}

/// A time left as the connection words count it down: "45 s", "2 min 14 s", "1 h 5 min".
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
