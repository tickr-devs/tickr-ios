/// What the check stage says of the broker and the bot's records.
public enum BrokerCheck: Hashable, Sendable {
  /// They agree, and no fence is on.
  case agrees
  /// Fences are on that raise no alarm (`StatusV1.fencesRaiseNoAlarm`): a pause, an ordinary close,
  /// a new stop on its way.
  case calmFences
  /// They disagree, or a fence that is an alarm is on.
  case fails
  /// Nothing has been compared yet.
  case unknown

  /// Live fences come first: the status is newer than any reconciliation.
  public init(fencesOn: Bool, calm: Bool, agreement: Agreement?) {
    if fencesOn {
      self = calm ? .calmFences : .fails
    } else {
      self = switch agreement {
      case .match: .agrees
      case .mismatch: .fails
      case nil: .unknown
      }
    }
  }

  /// Whether the records agree with the broker; nil while nothing says.
  public var agrees: Bool? { self == .unknown ? nil : self == .agrees }
}
