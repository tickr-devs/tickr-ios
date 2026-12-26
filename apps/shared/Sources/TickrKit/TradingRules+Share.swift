import Foundation

// A limit's second figure: a share of the account beside its dollars, the smaller of the two
// counting. The bot works out the dollars it comes to; the apps only show what it answers.

extension TradingRules {
  /// Whether the bot lets the owner hold `rule` to a share of the account too.
  public func offersShare(_ rule: TradingRule) -> Bool { value(rule)?.share != nil }

  /// The share the editor shows first: the present one, or what turning it on starts from.
  public func startingShare(_ rule: TradingRule) -> Decimal? {
    guard let share = value(rule)?.share else { return nil }
    guard share == 0 else { return share }
    switch rule {
    case .dailyLoss: return Self.dayShareStartsAt
    case .tradeLoss: return Self.tradeShareStartsAt
    default: return Self.sizeShareStartsAt
    }
  }

  static func shareStep(_ rule: TradingRule) -> Decimal {
    switch rule {
    case .dailyLoss: dayShareStep
    case .tradeLoss: tradeShareStep
    default: sizeShareStep
    }
  }

  /// The share a person typed ("5%", "0.5", "0,5"); nil without a digit or with a second mark.
  public static func typedShare(_ text: String) -> Decimal? {
    let parts = text.split(omittingEmptySubsequences: false) { marks.contains($0) }
      .map { $0.filter { $0.isASCII && $0.isNumber } }
    guard let whole = parts.first, parts.count <= wholeAndCents, parts.contains(where: { !$0.isEmpty }) else {
      return nil
    }
    let cents = parts.dropFirst().first ?? ""
    return decimal((whole.isEmpty ? noWhole : whole) + (cents.isEmpty ? "" : decimalMark + cents))
  }

  /// The most parts one mark makes of a share.
  private static let wholeAndCents = 2
  /// Before the decimals, as the bot writes them.
  private static let decimalMark = "."
  /// Before the mark of a share typed without a whole part (".5").
  private static let noWhole = "0"
  /// Percent of the account each share starts at when it is turned on.
  private static let dayShareStartsAt: Decimal = 5
  private static let tradeShareStartsAt = Decimal(5) / 10
  private static let sizeShareStartsAt: Decimal = 10
  /// Percent that − and + change it by.
  private static let dayShareStep = Decimal(5) / 10
  private static let tradeShareStep = Decimal(1) / 10
  private static let sizeShareStep: Decimal = 1
}

extension AccountLimitsV1 {
  /// The dollars in force for `rule`; nil for a rule without a share of the account.
  public func amount(_ rule: TradingRule) -> Decimal? {
    switch rule {
    case .dailyLoss: maxDailyLossUsd.value
    case .tradeLoss: plannedLossUsd.value
    case .positionSize: positionNotionalCapUsd.value
    default: nil
    }
  }
}

/// The dollars a limit comes to now, where a share of the account may set them.
public enum RuleInForce: Hashable, Sendable {
  /// The rule's own amount: no share is on.
  case amount
  /// What the bot says counts.
  case known(Decimal)
  /// A share is on, and the bot cannot say what it comes to before it has read the account.
  case unread
  /// A share is on, and this app has no answer of the bot for the present rules yet.
  case unknown
}

extension TradingRules {
  /// What `rule` comes to now, by the bot's own account document; `account` nil before it is read.
  /// A document from before the last change has the dollars of the rules before it, so it says nothing.
  public func inForce(_ rule: TradingRule, _ account: AccountV1?) -> RuleInForce {
    guard let share = value(rule)?.share, share != 0 else { return .amount }
    guard let account, changedAt.map({ account.readAt.date > $0 }) ?? true else { return .unknown }
    switch account.limitsInForce {
    case .known(let amounts): return amounts.amount(rule).map(RuleInForce.known) ?? .unknown
    case .unknown: return .unread
    case .unsupported: return .unknown
    }
  }

  /// When the bot last wrote a change, by its own clock, as the account document's time is.
  private var changedAt: Date? { versions.filter(\.isDone).map(\.at.date).max() }
}
