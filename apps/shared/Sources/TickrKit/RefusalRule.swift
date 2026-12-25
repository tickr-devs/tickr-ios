import Foundation

/// Whose rule refused an entry.
public enum RuleOwner: Hashable, Sendable {
  /// A limit the person sets in Trading rules (`TradingRule`).
  case you
  /// The bot's own rule.
  case bot

  public var title: LocalizedStringResource {
    switch self {
    case .you: L10n.refusedRuleYours
    case .bot: L10n.refusedRuleBot
    }
  }
}

extension RefusalCode {
  /// Whose rule this is; nil for the person's own pause, whose title says it.
  public var owner: RuleOwner? {
    switch self {
    case .entryStop: nil
    case .positionLimit, .notionalOverCap, .plannedLossOver, .dailyCeiling, .weeklyCeiling, .stopOutStreak: .you
    default: .bot
    }
  }

  /// The value and the limit of a rule whose value differs from one refusal to the next.
  var span: RuleSpan? {
    switch self {
    case .spreadTooWide: RuleSpan(value: .spread, limit: .limit, unit: .percent)
    case .quoteStale, .brokerReadStale: RuleSpan(value: .age, limit: .limit, unit: .seconds)
    case .notionalOverCap: RuleSpan(value: .notional, limit: .cap, unit: .dollars)
    case .plannedLossOver: RuleSpan(value: .plannedLoss, limit: .limit, unit: .dollars)
    default: nil
    }
  }

  /// Whether the refusal's sentence names nothing of the one symbol it refused.
  var saysTheSameOfAnySymbol: Bool {
    switch self {
    case .positionLimit, .workingEntryLimit, .stopOutStreak, .dailyCeiling, .beforeFirstEntry, .afterLastEntry,
      .outsideSession, .halfDay:
      true
    default: false
    }
  }
}

/// Which of a refusal's values the rule measures, against which limit, and in what unit.
struct RuleSpan: Hashable, Sendable {
  enum Unit {
    case percent, seconds, dollars

    /// "2%", "5 s", "$1,000"; nil for what is not a number.
    func text(_ value: String) -> String? {
      guard ReasonParam.number(value) != nil else { return nil }
      return switch self {
      case .percent: String(localized: L10n.refusedRulePercent(value))
      case .seconds: String(localized: L10n.refusedRuleSeconds(value))
      case .dollars: ReasonParam.amount(value)
      }
    }
  }

  /// The names the bot sends these values under (`refusal.params`).
  enum Param: String {
    case spread, age, notional, cap, limit
    case plannedLoss = "planned_loss"
  }

  let value: Param
  let limit: Param
  let unit: Unit
}

extension RefusalCause {
  /// Whose rule this is; nil for the person's own pause and for a cause this app does not know.
  public var owner: RuleOwner? { known?.owner }

  /// The refusal's own value that names its end: a sentence with it says the end already.
  static let endParam = "until"

  /// The rule's value in words, then when entries may resume where the bot sent an end the value does
  /// not say; nil where the title says it all or the bot sent neither.
  public var value: String? {
    let namesEnd = cooldown != nil || (detailText != nil && params[Self.endParam] != nil)
    let end = namesEnd ? nil : until.map { String(localized: L10n.dayReasonUntil(ClockText.minutes($0))) }
    let line = Board.joined(detailText, end)
    return line.isEmpty ? nil : line
  }

  /// The value alone: the sentence for a pause after a loss, else the one for this rule.
  private var detailText: String? {
    guard !titleSaysAll else { return nil }
    if let cooldown {
      return String(localized: L10n.refusedCooldown(
        ClockText.minutes(cooldown.loss), ClockText.minutes(cooldown.until)))
    }
    return phrase
  }
}
