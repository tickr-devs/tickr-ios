import Foundation

/// What Settings' broker keys card shows of GET /broker, the same on every app: one row per
/// environment's key, one more for a new key waiting to replace it, and what each row's press
/// explains. It only informs: a key is never entered or changed in the apps.
public struct BrokerKeyCard: Hashable, Sendable {
  /// What a row's badge says, and with it the row's colour.
  public enum State: Hashable, Sendable {
    /// The bot trades with this key and its reads succeed.
    case working
    /// The bot trades with this key, but the broker does not answer for it now.
    case noAnswer
    /// Working, and removed once every trade has closed.
    case removing
    /// Removed at once: the bot has stopped using it.
    case removingNow
    /// A live key the broker accepted that trades nothing until live trading is on.
    case checked
    /// A key that is set but that the bot never tried.
    case notChecked
    /// A new key the bot takes at its next start, in place of the one it trades with or of none.
    case atRestart(replaces: Bool)
    /// The broker or the bot refused the key; its cause in the person's language, if known.
    case refused(String?)
    /// No key is set.
    case missing
    /// A state from a newer bot.
    case other
  }

  public struct Row: Identifiable, Hashable, Sendable {
    /// Which key of its environment a row is.
    public enum Kind: Hashable, Sendable { case current, next }

    public struct ID: Hashable, Sendable {
      let environment: String
      let kind: Kind
    }

    public let id: ID
    public let realMoney: Bool
    public let last4: String?
    public let checkedAt: Date?
    public let state: State
    /// The bot trades in this row's environment, so a missing or refused key stops it.
    public let trades: Bool

    /// Whether the bot trades with this key now.
    var inUse: Bool { trades && (state == .working || state == .noAnswer) }

    /// Whether the row is an alarm: the environment the bot trades in has no key that works.
    public var alarms: Bool {
      guard trades, id.kind == .current else { return false }
      switch state {
      case .missing, .refused: return true
      default: return false
      }
    }
  }

  public let rows: [Row]

  /// `running`: the environment the bot runs in, as its status names it.
  public init(_ document: BrokerV1, running: String?) {
    rows = document.environments.flatMap { Self.rows($0, trades: $0.environment == running) }
  }

  private static func rows(_ item: BrokerEnvironmentV1, trades: Bool) -> [Row] {
    let current = Row(id: Row.ID(environment: item.environment, kind: .current), realMoney: item.realMoney,
      last4: item.active?.keyLast4, checkedAt: item.active?.checkedAt?.date, state: state(item, trades: trades),
      trades: trades)
    guard let change = item.change, change.kind == .replace else { return [current] }
    let next = Row(id: Row.ID(environment: item.environment, kind: .next), realMoney: item.realMoney,
      last4: change.keyLast4, checkedAt: nil, state: state(change, replaces: current.inUse),
      trades: trades)
    return [current, next]
  }

  private static func state(_ item: BrokerEnvironmentV1, trades: Bool) -> State {
    guard let key = item.active else { return .missing }
    switch key.state {
    case .refused: return .refused(key.causeText)
    case .other: return .other
    case .checking where trades: return .noAnswer
    case .checking: return .notChecked
    case .working:
      if let change = item.change, change.state != .refused {
        if change.kind == .removeWhenFlat { return .removing }
        if change.kind == .removeNow { return .removingNow }
      }
      return item.realMoney && item.liveOn != true ? .checked : .working
    }
  }

  private static func state(_ change: BrokerChangeV1, replaces: Bool) -> State {
    switch change.state {
    case .waitingFlat, .restartPending, .applying: .atRestart(replaces: replaces)
    case .refused: .refused(change.causeText)
    case .other: .other
    }
  }

  /// Whether a failed read says the bot has no such route (an older bot, the demo day): no card
  /// then, rather than a failure.
  public static func notServed(_ error: Error) -> Bool { BrokerAccountCard.notServed(error) }
}

extension BrokerKeyCard.Row {
  public var title: LocalizedStringResource {
    switch (id.kind, realMoney) {
    case (.current, false): BrokerKeyText.paperKey
    case (.current, true): BrokerKeyText.liveKey
    case (.next, false): BrokerKeyText.newPaperKey
    case (.next, true): BrokerKeyText.newLiveKey
    }
  }

  /// "···7Q2F"; nil while no key is set.
  public var masked: String? { last4.map { BrokerAccountText.mask + $0 } }

  public var badge: LocalizedStringResource {
    switch state {
    case .working: BrokerKeyText.working
    case .noAnswer: BrokerKeyText.noAnswer
    case .removing, .removingNow: BrokerKeyText.removing
    case .checked: BrokerKeyText.checked
    case .notChecked: BrokerKeyText.notChecked
    case .atRestart: BrokerKeyText.atRestart
    case .refused: BrokerKeyText.refused
    case .missing: BrokerKeyText.missing
    case .other: BrokerKeyText.other
    }
  }

  /// What the row's press says under its state.
  public var explanation: LocalizedStringResource {
    switch state {
    case .working: checkedAt.map { BrokerKeyText.workingLine(ClockText.minutes($0)) } ?? BrokerKeyText.workingPlain
    case .noAnswer: BrokerKeyText.noAnswerLine
    case .removing: BrokerKeyText.removingLine
    case .removingNow: BrokerKeyText.removingNowLine
    case .checked: BrokerKeyText.checkedLine
    case .notChecked: BrokerKeyText.notCheckedLine
    case .atRestart(let replaces): replaces ? BrokerKeyText.atRestartLine : BrokerKeyText.firstAtRestartLine
    case .refused(let cause): cause.map { BrokerKeyText.verbatim($0) } ?? BrokerKeyText.refusedLine
    case .missing: trades ? BrokerKeyText.missingLine : BrokerKeyText.missingIdleLine
    case .other: L10n.reasonOther
    }
  }
}
