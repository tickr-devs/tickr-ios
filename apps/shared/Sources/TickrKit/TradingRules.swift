import Foundation

/// The bot's trading rules as the apps show and change them, built from the settings the bot
/// answers: each rule's present value, a change that waits for the next trading day, what a new
/// value would mean, and the history. The bot checks every change again and has the last word.
public struct TradingRules: Sendable {
  /// When a change that waits starts to work; nil when the bot does not say.
  public let nextDay: Date?
  let base: [SettingsFileV1]
  let versions: [SettingsVersionV1]
  let specs: [String: SettingSpecV1]
  private let limits: [SettingRuleV1]
  let present: [String: String]
  let waiting: [String: String]
  /// Every owner's settings, strategies included: the history and a put-back reach them too.
  let described: [SettingID: SettingSpecV1]
  let held: [SettingID: String]

  public init(schema: SettingsSchemaV1, values: SettingsValuesV1, history: SettingsHistoryV1) {
    func mine(_ owner: String) -> Bool { owner == SettingKey.owner }
    specs = Dictionary(schema.settings.filter { mine($0.owner) }.map { ($0.key, $0) }) { first, _ in first }
    limits = schema.rules.filter { mine($0.owner) }
    present = Dictionary(values.values.filter { mine($0.owner) }.compactMap { value in
      value.value.map { (value.key, $0) }
    }) { first, _ in first }
    described = Dictionary(schema.settings.map { (SettingID($0.owner, $0.key), $0) }) { first, _ in first }
    held = Dictionary(values.values.compactMap { value in
      value.value.map { (SettingID(value.owner, value.key), $0) }
    }) { first, _ in first }
    base = values.files.filter { mine($0.owner) }
    nextDay = values.nextDayOpensAt?.date
    versions = history.versions
    // A later change of a key replaces its waiting one, so at most one waits; the last one read wins.
    waiting = Dictionary(history.versions.filter(\.isDone).flatMap(\.changes)
      .filter { mine($0.owner) && $0.isWaiting }.map { ($0.key, $0.after) }) { _, last in last }
  }

  /// Whether the bot offers the rule: it describes every setting behind it in words this app knows
  /// and has their values.
  public func offers(_ rule: TradingRule) -> Bool { value(rule) != nil }

  /// The rule's value now.
  public func value(_ rule: TradingRule) -> RuleValue? {
    guard rule.required.allSatisfy(understands) else { return nil }
    return read(rule) { present[$0] }
  }

  /// Whether this app can say what a change of `key` does: when it works and which way loosens.
  /// A setting that waits until the bot holds nothing, or a word of a newer bot, is not offered,
  /// so no change is ever sent as milder than it is.
  func understands(_ key: String) -> Bool {
    guard let spec = specs[key] else { return false }
    return Self.knownApplies.contains(spec.applies) && Self.knownLoosens.contains(spec.loosens)
  }

  /// The value that waits for the next trading day, without a figure that stays; nil when none does.
  /// A waiting setting this app does not understand counts for nothing: it can neither say nor cancel it.
  public func waitingValue(_ rule: TradingRule) -> RuleValue? {
    guard rule.keys.contains(where: { waiting[$0] != nil && understands($0) }) else { return nil }
    guard var value = read(rule, from: { waiting[$0] ?? present[$0] }) else { return nil }
    if let key = rule.shareKey {
      if waiting[key] == nil { value.share = nil }
      if rule.amountKey.flatMap({ waiting[$0] }) == nil { value.amount = nil }
    }
    return value
  }

  /// How many rules wait for the next trading day.
  public var waitingCount: Int { TradingRule.allCases.filter { waitingValue($0) != nil }.count }

  func read(_ rule: TradingRule, from text: (String) -> String?) -> RuleValue? {
    let on = rule.switchKey.map { text($0) }
    if let on, on != Self.yes, on != Self.no { return nil }
    guard let amountKey = rule.amountKey else { return RuleValue(amount: nil, isOn: on == Self.yes) }
    guard let amount = text(amountKey).flatMap(Self.decimal) else { return nil }
    let share = rule.shareKey.flatMap { understands($0) ? text($0) : nil }.flatMap(Self.decimal)
    return RuleValue(amount: amount, isOn: rule.zeroIsOff ? amount != 0 : on.map { $0 == Self.yes } ?? true, share: share)
  }

  // MARK: - a new value

  /// The amount the editor shows first: the present one, or what turning the rule on starts from.
  public func startingAmount(_ rule: TradingRule) -> Decimal? {
    guard let value = value(rule), let amount = value.amount else { return nil }
    guard rule.zeroIsOff, !value.isOn else { return amount }
    switch rule {
    case .weeklyLoss: return Self.weekStartsAt
    default: return Self.streakStartsAt
    }
  }

  /// The least amount the editor offers: the bot's own bound, and above a setting it must exceed.
  public func least(_ rule: TradingRule, _ figure: RuleFigure = .amount) -> Decimal {
    guard let key = rule.key(figure), let spec = specs[key] else { return 1 }
    let step = spec.step?.value ?? 1
    var least = spec.minimum?.value ?? step
    // An exclusive bound, and 0 where it means off: the first step above it.
    if !spec.minimumInclusive || (rule.zeroIsOff(figure) && least == 0) { least += step }
    for limit in limits where limit.right == key {
      guard let left = present[limit.left].flatMap(Self.decimal) else { continue }
      least = max(least, limit.compare == Self.below ? Self.next(after: left, step: step) : left)
    }
    return least
  }

  /// The largest amount the bot takes: its own bound, and below a setting it must stay under; nil
  /// when it names none.
  public func most(_ rule: TradingRule, _ figure: RuleFigure = .amount) -> Decimal? {
    guard let key = rule.key(figure), let spec = specs[key] else { return nil }
    let step = spec.step?.value ?? 1
    var bounds = [spec.maximum?.value].compactMap { $0 }
    for limit in limits where limit.left == key {
      guard let right = present[limit.right].flatMap(Self.decimal) else { continue }
      let last = Self.next(after: right - step, step: step)  // the last multiple at or below
      bounds.append(limit.compare == Self.below && last == right ? last - step : last)
    }
    return bounds.min()
  }

  /// How much − and + change the amount: about a tenth of the present one, a round figure; a
  /// share's step is its rule's own.
  public func step(_ rule: TradingRule, _ figure: RuleFigure = .amount) -> Decimal {
    if figure == .share { return Self.shareStep(rule) }
    switch rule.unit {
    case .count, nil: return 1
    case .dollars: return Self.roundTenth(startingAmount(rule) ?? 1)
    }
  }

  /// The amount after one press of + (`up`) or −: the next round figure that way, within bounds.
  public func stepped(
    _ rule: TradingRule, _ figure: RuleFigure = .amount, from amount: Decimal, up: Bool
  ) -> Decimal {
    let step = step(rule, figure)
    let floor = Self.next(after: amount - step, step: step)  // the last multiple at or below
    let target = up ? floor + step : (floor == amount ? amount - step : floor)
    return clamped(rule, target, figure)
  }

  /// `amount` within the rule's bounds and on the bot's own step.
  public func clamped(_ rule: TradingRule, _ amount: Decimal, _ figure: RuleFigure = .amount) -> Decimal {
    let step = rule.key(figure).flatMap { specs[$0]?.step?.value } ?? 1
    let whole = Self.next(after: amount - step, step: step)
    let low = max(whole, least(rule, figure))
    return most(rule, figure).map { min(low, $0) } ?? low
  }

  /// The amount a person typed ("$5,000", "5.000", "30"); nil without one. The app writes amounts
  /// one way in every region while a keyboard has its own marks, so a period and a comma are told
  /// apart by what follows: three digits are thousands, up to two are cents, and anything else is
  /// no amount. Cents are left out, as the bot counts these rules in whole dollars; `clamped`
  /// brings it within bounds.
  public static func typed(_ text: String) -> Decimal? {
    let groups = text.split(omittingEmptySubsequences: false) { marks.contains($0) }
      .map { $0.filter { $0.isASCII && $0.isNumber } }
    guard let first = groups.first, !first.isEmpty else { return nil }
    let rest = groups.dropFirst()
    let thousands = rest.prefix { $0.count == thousandDigits }
    let cents = rest.dropFirst(thousands.count)
    guard cents.count <= 1, cents.allSatisfy({ $0.count <= centDigits }),
      thousands.isEmpty || (first.count <= thousandDigits && !first.hasPrefix(noDollars)) else { return nil }
    return decimal(first + thousands.joined())
  }

  /// What setting `rule` to `new` means, by the bot's rules for each setting it changes.
  public func effect(_ rule: TradingRule, _ new: RuleValue) -> RuleEffect {
    .together(drafts(rule, new).map(effect))
  }

  func effect(_ draft: SettingDraft) -> RuleEffect {
    guard let spec = specs[draft.key], let old = present[draft.key], old != draft.value else { return .same }
    guard let before = Self.number(old), let after = Self.number(draft.value), before != after else { return .same }
    let raised = after > before
    let loosens = switch spec.loosens {
    case Self.raise: raised
    case Self.lower: !raised
    case Self.raiseOrOff: before != 0 && (raised || after == 0)
    default: false
    }
    if loosens { return .nextDay(loosens: true) }
    return spec.applies == Self.nextSession ? .nextDay(loosens: false) : .atOnce
  }

  /// The settings `rule` at `new` writes: all of the rule's, so a waiting change of any of them
  /// is replaced too.
  func drafts(_ rule: TradingRule, _ new: RuleValue) -> [SettingDraft] {
    var drafts: [SettingDraft] = []
    if let key = rule.switchKey {
      drafts.append(SettingDraft(owner: SettingKey.owner, key: key, value: new.isOn ? Self.yes : Self.no))
    }
    if let key = rule.amountKey, let amount = new.amount {
      let off = rule.zeroIsOff && !new.isOn
      drafts.append(SettingDraft(owner: SettingKey.owner, key: key, value: "\(off ? 0 : amount)"))
    }
    if let key = rule.shareKey, understands(key), let share = new.share {
      drafts.append(SettingDraft(owner: SettingKey.owner, key: key, value: "\(share)"))
    }
    return drafts
  }

  /// The most all open trades together may lose at their stops with `rule` at `amount`: the loss
  /// per trade times the open positions; nil for the other rules.
  public func openRisk(_ rule: TradingRule, at amount: Decimal) -> Decimal? {
    switch rule {
    case .tradeLoss: value(.openPositions)?.amount.map { $0 * amount }
    case .openPositions: value(.tradeLoss)?.amount.map { $0 * amount }
    default: nil
    }
  }
}

// MARK: - the bot's words and figures

extension TradingRules {
  /// TOML's two booleans.
  static let yes = "true"
  static let no = "false"
  /// `applies`, `loosens`, `compare`, `kind` and `state` as the bot writes them.
  static let nextSession = "next_session"
  static let raise = "raise"
  static let lower = "lower"
  static let raiseOrOff = "raise_or_off"
  static let never = "never"
  static let atOnce = "at_once"
  /// The words `effect` can answer for.
  private static let knownApplies: Set<String> = [atOnce, nextSession]
  private static let knownLoosens: Set<String> = [raise, lower, raiseOrOff, never]
  static let below = "<"
  static let promoted = "promote"
  static let rolledBack = "rollback"
  static let notWritten = "not_written"
  static let done = "done"
  static let pending = "pending"
  static let superseded = "superseded"
  /// What may stand before thousands or cents in a typed amount.
  static let marks: Set<Character> = [".", ","]
  private static let thousandDigits = 3
  /// What no amount in thousands starts with ("0.500" is half a dollar).
  private static let noDollars = "0"
  private static let centDigits = 2
  /// Dollars a weekly limit starts at when it is turned on.
  static let weekStartsAt: Decimal = 1000
  /// Losses in a row the stop starts at when it is turned on.
  static let streakStartsAt: Decimal = 4

  static func decimal(_ text: String) -> Decimal? { (try? DecimalString(text))?.value }

  /// A value as a number, a switch as 0 or 1, as the bot compares them.
  static func number(_ text: String) -> Decimal? {
    text == yes ? 1 : text == no ? 0 : decimal(text)
  }

  /// The first multiple of `step` above `value`.
  static func next(after value: Decimal, step: Decimal) -> Decimal {
    var steps = value / step
    var whole = Decimal()
    NSDecimalRound(&whole, &steps, 0, .down)
    if whole > steps { whole -= 1 }  // rounding is towards zero: below zero it went up
    return (whole + 1) * step
  }

  /// A tenth of `amount` as 1, 2 or 5 times a power of ten, never below 1: 5000 gives 500,
  /// 1000 gives 100, 60 gives 5.
  static func roundTenth(_ amount: Decimal) -> Decimal {
    var step: Decimal = 1
    let tenth = amount / decade
    while true {
      for factor in roundFactors.dropFirst() where step * factor > tenth { return step * smaller(factor) }
      step *= decade
    }
  }

  /// Ten: the base of `roundTenth`'s figures.
  private static let decade: Decimal = 10
  /// The figures a step may start with, and the next decade's first.
  private static let roundFactors: [Decimal] = [1, 2, 5, 10]

  private static func smaller(_ factor: Decimal) -> Decimal {
    roundFactors.last { $0 < factor } ?? 1
  }
}

/// A setting's name across every owner's file.
struct SettingID: Hashable {
  let owner: String
  let key: String

  init(_ owner: String, _ key: String) {
    self.owner = owner
    self.key = key
  }
}

extension SettingSpecV1 {
  /// The bot's words for the setting, in the app's language.
  var words: String { Locale.current.language.languageCode == .spanish ? descriptionEs : descriptionEn }
}

extension SettingsVersionV1 {
  var isDone: Bool { state == TradingRules.done }
}

extension SettingsVersionChangeV1 {
  var id: SettingID { SettingID(owner, key) }
  var isWaiting: Bool { state == TradingRules.pending }
  var isDropped: Bool { state == TradingRules.superseded }
}
