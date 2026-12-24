import Foundation

/// What the System card says about each of its rows (GET /system), apart from how it looks: the
/// same judgement on the Mac and the phone. Red (`danger`) only when the bot cannot start; anything
/// that needs a look but is not dangerous is `attention`; a state that is expected now (the bot not
/// running, a weekend) is `idle`.
public enum SystemCard {
  public enum Health: Sendable, Hashable { case good, attention, danger, idle, unknown }

  /// The Webull link: judged only while the bot runs (an old read is expected otherwise). A bot that
  /// fell silent without saying "stopped" leaves the link unknown: its last read says nothing of now.
  public static func link(_ system: SystemV1) -> Health {
    switch system.brokerLink.state {
    case .unknown: return .unknown
    case _ where system.botSilent: return .unknown
    case _ where !system.botRunning: return .idle
    case .fresh: return .good
    case .aging, .stale: return .attention
    }
  }

  /// The latest preflight: a result of an earlier day is history (idle), today's says whether
  /// the bot could start.
  public static func morningCheck(_ system: SystemV1) -> Health {
    guard let check = system.morningCheck else { return notRunYet(system) ? .idle : .unknown }
    guard check.day == today(system) else { return .idle }
    switch check.outcome {
    case .ready: return .good
    case .noSession: return .idle
    case .configInvalid: return .danger
    case .failed: return check.blocksStart ? .danger : .attention
    }
  }

  /// No morning check has run yet, rather than one that cannot be read.
  public static func notRunYet(_ system: SystemV1) -> Bool {
    system.morningCheck == nil
      && system.morningCheckCauseCodes.contains { $0.code == ProseReason.noPreflightRecord.rawValue }
  }

  /// Model training: nothing reporting is idle, a failed job needs a look.
  public static func training(_ system: SystemV1) -> Health {
    guard let training = system.training else {
      return system.trainingCauseCodes.contains { $0.code == ProseReason.noTrainingJob.rawValue }
        ? .idle : .unknown
    }
    return training.state == .failed ? .attention : .good
  }

  /// Every row's health.
  public static func all(_ system: SystemV1) -> [Health] {
    [link(system), morningCheck(system), training(system)]
  }

  /// Rows that need a look (attention, danger, or a state that cannot be judged), for the card's
  /// pill: "All good" only when every row says so or is idle.
  public static func needingALook(_ system: SystemV1) -> Int {
    all(system).filter { $0 == .attention || $0 == .danger || $0 == .unknown }.count
  }

  /// The New York date the document was served on.
  public static func today(_ system: SystemV1) -> WireDate {
    WireDate(newYorkDateOf: system.servedAt.date)
  }

  /// The ages the card writes, in whole units: under a minute in seconds, under an hour in
  /// minutes, then hours.
  public enum Age: Sendable, Hashable {
    case seconds(Int), minutes(Int), hours(Int)

    /// Seconds in a minute and in an hour.
    static let minute = 60
    static let hour = 3600

    public init(since date: Date, now: Date) {
      let seconds = max(0, Int(now.timeIntervalSince(date)))
      if seconds < Self.minute {
        self = .seconds(seconds)
      } else if seconds < Self.hour {
        self = .minutes(seconds / Self.minute)
      } else {
        self = .hours(seconds / Self.hour)
      }
    }
  }
}

public extension SystemV1 {
  /// Whether the bot runs now by a status that is not stale.
  var botRunning: Bool { botState == .running && !statusStale }
  /// Whether the bot's status is old although its last one did not say that it stopped, as
  /// `StatusResponseV1.silent`.
  var botSilent: Bool { statusStale && botState != nil && botState != .stopped }
  var morningCheckCauseText: String? { ApiText.prose(morningCheckCauseCodes, text: morningCheckCause) }
  var trainingCauseText: String? { ApiText.prose(trainingCauseCodes, text: trainingCause) }
}

/// The preflight's check codes (`PreflightCheckV1.name`).
public enum PreflightCheckName: String, Sendable {
  case config, disk, calendar, credentials, token, strategy, database
  case codeVersion = "code-version"
  case alertChannel = "alert-channel"
  case tokenDir = "token-dir"
  case stopMarker = "stop-marker"
}
