import SwiftUI
import TickrKit

// How each trading rule is named, drawn and written, one set for the iPhone, the iPad and the Mac
// (mockup PRules): its symbol and colour, its value in words, and what a change of it means.

extension TradingRule {
  var title: LocalizedStringResource {
    switch self {
    case .dailyLoss: TradingRulesText.dailyLoss
    case .weeklyLoss: TradingRulesText.weeklyLoss
    case .tradeLoss: TradingRulesText.tradeLoss
    case .positionSize: TradingRulesText.positionSize
    case .openPositions: TradingRulesText.openPositions
    case .lossStreak: TradingRulesText.lossStreak
    case .premarket: TradingRulesText.premarket
    case .afterHours: TradingRulesText.afterHours
    }
  }

  /// What the rule does; `most`: the largest amount the bot takes, which the open positions name.
  func note(most: Decimal?) -> LocalizedStringResource {
    switch self {
    case .dailyLoss: TradingRulesText.dailyLossNote
    case .weeklyLoss: TradingRulesText.weeklyLossNote
    case .tradeLoss: TradingRulesText.tradeLossNote
    case .positionSize: TradingRulesText.positionSizeNote
    case .openPositions: most.map { TradingRulesText.openPositionsMost("\($0)") } ?? TradingRulesText.openPositionsNote
    case .lossStreak: TradingRulesText.lossStreakNote
    case .premarket, .afterHours: TradingRulesText.hoursNote
    }
  }

  /// The words beside the sheet's switch.
  var switchTitle: LocalizedStringResource {
    switch self {
    case .premarket, .afterHours: TradingRulesText.tradeHours
    default: TradingRulesText.useLimit
    }
  }

  var symbol: String {
    switch self {
    case .dailyLoss: RuleSymbol.dayLoss
    case .weeklyLoss: RuleSymbol.weekLoss
    case .tradeLoss: RuleSymbol.tradeLoss
    case .positionSize: RuleSymbol.size
    case .openPositions: RuleSymbol.positions
    case .lossStreak: RuleSymbol.streak
    case .premarket: RuleSymbol.premarket
    case .afterHours: RuleSymbol.afterHours
    }
  }

  var colour: Color {
    switch self {
    case .dailyLoss: Palette.ruleDayLoss
    case .weeklyLoss: Palette.ruleWeekLoss
    case .tradeLoss: Palette.ruleTradeLoss
    case .positionSize: Palette.ruleSize
    case .openPositions: Palette.rulePositions
    case .lossStreak: Palette.ruleStreak
    case .premarket: Palette.rulePremarket
    case .afterHours: Palette.ruleAfterHours
    }
  }

  /// `value` in words: "$5,000", "20", "On", "Off"; with a share "$5,000 or 5% of account", and
  /// the share alone where only it moved ("5% of account", "share off").
  func words(_ value: RuleValue) -> String {
    guard value.isOn else { return String(localized: TradingRulesText.off) }
    let amount = value.amount.flatMap(amountWords)
    guard let share = value.share else { return amount ?? String(localized: TradingRulesText.on) }
    guard share != 0 else { return amount ?? String(localized: TradingRulesText.shareOff) }
    let part = String(localized: TradingRulesText.share(Percent.set(share)))
    return amount.map { String(localized: TradingRulesText.amountOrShare($0, part)) } ?? part
  }

  /// One figure of the rule: "$5,000", "20", or its share's "5%".
  func words(_ figure: RuleFigure, _ amount: Decimal) -> String {
    switch figure {
    case .amount: amountWords(amount) ?? ""
    case .share: Percent.set(amount)
    }
  }

  private func amountWords(_ amount: Decimal) -> String? {
    switch unit {
    case .dollars: Money.wholeUSD(amount)
    case .count: "\(amount)"
    case nil: nil
    }
  }

  /// The session the rule turns on and off, "04:00–09:30 ET", from the day the bot sends; nil for a
  /// limit and while the bot names no such hours.
  func span(_ hours: SessionTimesV1?) -> LocalizedStringResource? {
    guard let hours else { return nil }
    switch self {
    case .premarket: return hours.premarketOpen.map { RuleWords.span($0.date, hours.regularOpen.date) }
    case .afterHours: return hours.extendedClose.map { RuleWords.span(hours.regularClose.date, $0.date) }
    default: return nil
    }
  }
}

/// Symbols of the trading rules' tiles that no shared meaning has (`Symbols`).
enum RuleSymbol {
  /// A day's loss limit.
  static let dayLoss = "chart.line.downtrend.xyaxis"
  /// A week's limit.
  static let weekLoss = "calendar"
  /// One trade's limit.
  static let tradeLoss = "scope"
  /// A position's size.
  static let size = "chart.bar.fill"
  /// How many positions are open.
  static let positions = "square.grid.2x2.fill"
  /// Losses in a row.
  static let streak = "xmark.octagon.fill"
  /// The pre-market.
  static let premarket = "sunrise.fill"
  /// The regular session.
  static let regular = "sun.max.fill"
  /// After hours.
  static let afterHours = "moon.fill"
  /// A rule that never changes.
  static let fixed = "checkmark.shield.fill"
  /// The lock on its badge.
  static let lock = "lock.fill"
  /// The change history.
  static let history = "clock.arrow.circlepath"
  /// A change that waits for its day.
  static let waits = "clock"
  /// A stricter value.
  static let stricter = "checkmark.shield"
  /// The present value: no change.
  static let same = "equal.circle"
  /// The hold card's tile when no check of the owner follows.
  static let set = "checkmark"
  /// The figure's button that lowers it.
  static let less = "minus"
  /// The figure's button that raises it.
  static let more = "plus"
}

/// When things start, in words shared by the rules' screens.
enum RuleWords {
  /// Between two facts on one line.
  static let separator = " · "

  /// `words` where they begin a line: "Share off".
  static func opening(_ words: String) -> String { words.prefix(1).localizedUppercase + words.dropFirst() }

  static func span(_ from: Date, _ to: Date) -> LocalizedStringResource {
    TradingRulesText.span(ClockText.minutes(from), ClockText.minutes(to))
  }

  /// "Tue Nov 17, 04:00 ET", or "the next trading day" when the bot names no moment.
  static func moment(_ date: Date?) -> String {
    guard let date else { return String(localized: TradingRulesText.nextDay) }
    return String(localized: TradingRulesText.moment(DayText.day(date), ClockText.minutes(date)))
  }

  /// The same short, for a row: "Tue 04:00".
  static func short(_ date: Date?) -> String {
    date.map { ClockText.weekdayMinutes($0) } ?? String(localized: TradingRulesText.nextDay)
  }
}

/// This device's check of the owner, as the hold card shows it: "Face ID" and its symbol.
public struct OwnerCheckLook: Hashable, Sendable {
  public let name: String
  public let symbol: String

  /// `symbol`: a lock where the device names none of its own.
  public init(name: String, symbol: String? = nil) {
    self.name = name
    self.symbol = symbol ?? RuleSymbol.lock
  }
}

/// This device's check of the owner before a looser rule, for screens that more than one device
/// shows: its look and the check itself, with the reason the device says.
public struct RulesOwner {
  public let look: OwnerCheckLook
  public let check: @MainActor (String) async -> OwnerCheck

  public init(look: OwnerCheckLook, check: @escaping @MainActor (String) async -> OwnerCheck) {
    self.look = look
    self.check = check
  }

  /// Until the device has set its own: nothing that needs the owner is sent.
  public static var unset: RulesOwner {
    let name = String(localized: CommandCardText.password)
    return RulesOwner(look: OwnerCheckLook(name: name)) { _ in
      .unavailable(String(localized: TradingRulesText.checkFailed(name)))
    }
  }
}

extension RuleEffect {
  var tone: Tone {
    switch self {
    case .same: .neutral
    case .atOnce, .nextDay(loosens: false): .accent
    case .nextDay(loosens: true): .warning
    }
  }

  var symbol: String {
    switch self {
    case .same: RuleSymbol.same
    case .atOnce: RuleSymbol.stricter
    case .nextDay: RuleSymbol.waits
    }
  }

  /// "Looser. Starts Tue Nov 17, 04:00 ET": what the change means and when it works.
  func title(_ rule: TradingRule, from day: Date?) -> LocalizedStringResource {
    switch self {
    case .same: TradingRulesText.noChange
    case .atOnce: TradingRulesText.atOnce
    case .nextDay(loosens: false): TradingRulesText.starts(RuleWords.moment(day))
    case .nextDay(loosens: true):
      if rule.unit == nil {
        TradingRulesText.hoursLooser(RuleWords.moment(day))
      } else {
        TradingRulesText.looser(RuleWords.moment(day))
      }
    }
  }

  func note(_ rule: TradingRule, check: String) -> LocalizedStringResource {
    switch self {
    case .same: TradingRulesText.noChangeNote
    case .atOnce: TradingRulesText.atOnceNote
    case .nextDay(loosens: false): rule.unit == nil ? TradingRulesText.startsNote : TradingRulesText.limitStartsNote
    case .nextDay(loosens: true):
      if rule.unit == nil { TradingRulesText.hoursLooserNote(check) } else { TradingRulesText.looserNote(check) }
    }
  }
}

extension TradingRulesStore.Phase {
  /// The hold card's state.
  var card: ActionCard.Phase {
    switch self {
    case .ready: .ready
    case .sending: .loading
    case .done: .done
    }
  }
}
