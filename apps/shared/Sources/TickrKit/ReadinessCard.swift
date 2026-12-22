import Foundation

/// What Settings' live-trading readiness card shows (boards MacGateAlerts and IOSGateAlerts), the
/// same on every app: the bot's checks in its order, how many passed, the first that did not, and
/// the owner's approval. It only informs: nothing here turns live trading on.
public struct ReadinessCard: Hashable, Sendable {
  /// One check as a row.
  public struct Row: Identifiable, Hashable, Sendable {
    /// The check's place in the bot's list.
    public let id: Int
    public let check: ReadinessCheckV1
    /// The approval record of the check's environment, which tells "not signed" from "not valid".
    let approval: AuthorizationRecordV1?

    /// How far a counted check is ("3 / 5" is 0.6); nil for a check that is not a count.
    public var progress: Double? {
      guard check.code == .cleanDays, let value = check.value else { return nil }
      let parts = value.split(separator: Self.countSeparator).map { Double($0.trimmingCharacters(in: .whitespaces)) }
      guard parts.count == 2, let done = parts[0], let needed = parts[1], needed > 0 else { return nil }
      return min(max(done / needed, 0), 1)
    }

    /// Between the two numbers of a counted check's value (docs/api.md, "N / M").
    static let countSeparator: Character = "/"
  }

  /// The owner's approval of live trading.
  public enum Approval: Hashable, Sendable {
    case notSigned
    /// Signed and the bot's gate takes it; the day as the record says it, nil when it names none.
    case signed(WireDate?)
    /// A record is there but the gate refuses it; why, in the person's language.
    case notValid(String)
  }

  public let rows: [Row]
  /// Nil when no environment needs an approval.
  public let approval: Approval?
  /// What an approval must carry: the configuration's own code (a hash, not a secret).
  public let codeToSign: String

  public init(_ document: ReadinessV1) {
    let records = Dictionary(document.environments.map { ($0.name, $0.authorization) }) { first, _ in first }
    rows = document.checklist.enumerated().map { place, check in
      Row(id: place, check: check, approval: records[check.environment] ?? nil)
    }
    approval = document.environments.lazy.compactMap(\.authorization).first.map(Self.approval)
    codeToSign = document.configDigest
  }

  public var passed: Int { rows.count { $0.check.state == .pass } }
  /// The first check that has not passed; nil when all did.
  public var next: Row? { rows.first { $0.check.state != .pass } }
  public var ready: Bool { next == nil && !rows.isEmpty }
  public var fraction: Double { rows.isEmpty ? 0 : Double(passed) / Double(rows.count) }

  static func approval(_ record: AuthorizationRecordV1) -> Approval {
    if record.valid { return .signed(record.approvedOn.flatMap { try? WireDate($0) }) }
    guard record.present else { return .notSigned }
    return .notValid(GateReason(rawValue: record.code)?.text(record.params) ?? record.cause)
  }

  /// Whether a failed read says the bot has no such route (an older bot, the demo day): no card
  /// then, rather than a failure.
  public static func notServed(_ error: Error) -> Bool { BrokerAccountCard.notServed(error) }
}

extension ReadinessCard.Row {
  public var title: LocalizedStringResource {
    switch check.code {
    case .cleanDays: ReadinessText.cleanDays
    case .preflight: ReadinessText.preflight
    case .unattendedSafeguard: ReadinessText.watchdog
    case .keys: ReadinessText.keys
    case .dataProbe: ReadinessText.dataProbe
    case .tradingEnabled: ReadinessText.tradingEnabled
    case .authorization: ReadinessText.authorization
    case .other: ReadinessText.otherCheck
    }
  }

  /// What the check found, in the person's language ("3 / 5", "missing", "last Nov 13").
  public func value(locale: Locale = .autoupdatingCurrent) -> String {
    if check.code == .cleanDays, let value = check.value { return value }
    if check.state == .unknown {
      let day = check.value.flatMap { try? WireDate($0) }
      return String(localized: day.map { ReadinessText.last($0.dayText(locale: locale)) } ?? ReadinessText.notKnown)
    }
    return String(localized: word(passed: check.state == .pass))
  }

  /// The word for a check proven one way or the other.
  private func word(passed: Bool) -> LocalizedStringResource {
    switch check.code {
    case .preflight: passed ? ReadinessText.passed : ReadinessText.failed
    case .unattendedSafeguard: passed ? ReadinessText.on : ReadinessText.off
    case .keys: passed ? ReadinessText.keysSet : ReadinessText.missing
    case .tradingEnabled: passed ? ReadinessText.yes : ReadinessText.no
    case .authorization:
      if passed { ReadinessText.signed } else if approval?.present == true { ReadinessText.notValid } else {
        ReadinessText.notSigned
      }
    case .cleanDays, .dataProbe, .other: passed ? ReadinessText.passed : ReadinessText.notYet
    }
  }
}
