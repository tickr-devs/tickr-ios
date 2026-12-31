/// What the check stage says of the broker and the bot's records.
public enum BrokerCheck: Hashable, Sendable {
  /// They agree, and no fence is on.
  case agrees
  /// They agreed when the bot was last heard, and no fence was on: nothing says so of now.
  case agreed
  /// Fences are on that raise no alarm (`StatusV1.fencesRaiseNoAlarm`): a pause, an ordinary close,
  /// a new stop on its way.
  case calmFences
  /// They disagree, or a fence that is an alarm is on.
  case fails
  /// Nothing has been compared yet.
  case unknown

  /// Live fences come first: the status is newer than any reconciliation. `current`: the
  /// last comparison still holds (`BotHearing.holdsLastCheck`); else a match is an old one, a mismatch
  /// stays one.
  public init(fencesOn: Bool, calm: Bool, agreement: Agreement?, current: Bool) {
    if fencesOn {
      self = calm ? .calmFences : .fails
    } else {
      self = switch agreement {
      case .match: current ? .agrees : .agreed
      case .mismatch: .fails
      case nil: .unknown
      }
    }
  }

<<<<<<< HEAD
  /// Whether the records agree with the broker; nil while nothing says.
  public var agrees: Bool? { self == .unknown ? nil : self == .agrees }
=======
  /// A recorded day's check, from its clean-day verdict (the bot keeps only the latest
  /// reconciliation, so the day's flow has none): a mismatch the journal recorded, else agreement
  /// when the day had reconciliation passes; unknown while the verdict is.
  public init(recorded clean: CleanDay?) {
    self = if clean?.causes.contains(where: { $0.kind == .reconcileMismatch }) == true {
      .fails
    } else if let clean, clean.verdict != .unknown, clean.reconcileRows > 0 {
      .agrees
    } else {
      .unknown
    }
  }

  /// Whether the records agree with the broker, or did when last heard; nil while nothing says.
  public var agrees: Bool? { self == .unknown ? nil : self == .agrees || self == .agreed }
>>>>>>> origin/main
}
