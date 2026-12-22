import Foundation

/// A rule of the bot the owner changes from the apps ("Trading rules"), in the screen's order.
/// The bot's other settings are engineering values and stay out of the screen.
public enum TradingRule: String, CaseIterable, Hashable, Sendable, Identifiable {
  case dailyLoss = "daily-loss"
  case weeklyLoss = "weekly-loss"
  case tradeLoss = "trade-loss"
  case positionSize = "position-size"
  case openPositions = "open-positions"
  case lossStreak = "loss-streak"
  case lossPause = "loss-pause"
  case premarket
  case afterHours = "after-hours"

  public var id: String { rawValue }

  /// The limits, then the hours: the screen's two cards.
  public static let limits: [TradingRule] = [
    .dailyLoss, .weeklyLoss, .tradeLoss, .positionSize, .openPositions, .lossStreak, .lossPause,
  ]

  /// What the rule's amount counts; nil for a rule that is only on or off.
  public enum Unit: Hashable, Sendable {
    case dollars, count, minutes
  }

  public var unit: Unit? {
    switch self {
    case .dailyLoss, .weeklyLoss, .tradeLoss, .positionSize: .dollars
    case .openPositions, .lossStreak: .count
    case .lossPause: .minutes
    case .premarket, .afterHours: nil
    }
  }

  /// The setting that holds the rule's amount.
  var amountKey: String? {
    switch self {
    case .dailyLoss: SettingKey.dailyLoss
    case .weeklyLoss: SettingKey.weeklyLoss
    case .tradeLoss: SettingKey.tradeLoss
    case .positionSize: SettingKey.positionSize
    case .openPositions: SettingKey.openPositions
    case .lossStreak: SettingKey.lossStreak
    case .lossPause: SettingKey.pauseMinutes
    case .premarket, .afterHours: nil
    }
  }

  /// The setting that turns the rule on and off, when it is one of its own.
  var switchKey: String? {
    switch self {
    case .lossPause: SettingKey.pauseOn
    case .premarket: SettingKey.premarket
    case .afterHours: SettingKey.afterHours
    default: nil
    }
  }

  /// An amount of 0 turns the rule off.
  var zeroIsOff: Bool { self == .weeklyLoss || self == .lossStreak }

  /// The rule can be turned off.
  public var hasSwitch: Bool { switchKey != nil || zeroIsOff }

  var keys: [String] { [switchKey, amountKey].compactMap { $0 } }

  static func holding(_ key: String) -> TradingRule? { allCases.first { $0.keys.contains(key) } }
}

/// The bot's names of the settings behind the rules.
enum SettingKey {
  /// The owner of every setting here: the bot itself, not a strategy.
  static let owner = "platform"
  static let dailyLoss = "risk.max_daily_loss_usd"
  static let weeklyLoss = "risk.max_weekly_loss_usd"
  static let tradeLoss = "risk.planned_loss_usd"
  static let positionSize = "risk.position_notional_cap_usd"
  static let openPositions = "risk.max_open_positions"
  static let lossStreak = "risk.stop_out_streak_limit"
  static let pauseOn = "risk.symbol_cooldown_after_loss_enabled"
  static let pauseMinutes = "risk.symbol_cooldown_minutes_after_loss"
  static let premarket = "session.premarket_enabled"
  static let afterHours = "session.postmarket_enabled"
}

/// A rule's value: its amount, nil for a rule that is only on or off, and whether it is on.
public struct RuleValue: Hashable, Sendable {
  public var amount: Decimal?
  public var isOn: Bool

  public init(amount: Decimal?, isOn: Bool = true) {
    self.amount = amount
    self.isOn = isOn
  }
}

/// What a change of a rule means, by the bot's own rules for its settings.
public enum RuleEffect: Hashable, Sendable {
  /// The present value: nothing to change.
  case same
  /// Stricter: works for new entries at once.
  case atOnce
  /// Waits for the bot's next trading day; `loosens`: it allows more risk, so the owner confirms
  /// with this device's check.
  case nextDay(loosens: Bool)

  /// The owner confirms with Face ID, Touch ID or the passcode.
  public var needsOwner: Bool { self == .nextDay(loosens: true) }

  /// The effect of several changes sent as one: the one that asks and waits the most.
  static func together(_ effects: [RuleEffect]) -> RuleEffect {
    for effect in [RuleEffect.nextDay(loosens: true), .nextDay(loosens: false), .atOnce] where effects.contains(effect) {
      return effect
    }
    return .same
  }
}
