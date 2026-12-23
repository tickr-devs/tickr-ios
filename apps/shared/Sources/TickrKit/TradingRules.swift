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
  private let present: [String: String]
  private let waiting: [String: String]

  public init(schema: SettingsSchemaV1, values: SettingsValuesV1, history: SettingsHistoryV1) {
    func mine(_ owner: String) -> Bool { owner == SettingKey.owner }
    specs = Dictionary(schema.settings.filter { mine($0.owner) }.map { ($0.key, $0) }) { first, _ in first }
    limits = schema.rules.filter { mine($0.owner) }
    present = Dictionary(values.values.filter { mine($0.owner) }.compactMap { value in
      value.value.map { (value.key, $0) }
    }) { first, _ in first }
    base = values.files.filter { mine($0.owner) }
    nextDay = values.nextDayOpensAt?.date
    versions = history.versions
    // A later change of a key replaces its waiting one, so at most one waits; the last one read wins.
    waiting = Dictionary(history.versions.filter(\.isDone).flatMap(\.changes)
      .filter { mine($0.owner) && $0.isWaiting }.map { ($0.key, $0.after) }) { _, last in last }
  }

  /// Whether the bot offers the rule: it describes every setting behind it and has their values.
  public func offers(_ rule: TradingRule) -> Bool { value(rule) != nil }

  /// The rule's value now.
  public func value(_ rule: TradingRule) -> RuleValue? {
    guard rule.required.allSatisfy({ specs[$0] != nil }) else { return nil }
    return read(rule) { present[$0] }
  }

  /// The value that waits for the next trading day, without a figure that stays; nil when none does.
  public func waitingValue(_ rule: TradingRule) -> RuleValue? {
    guard rule.keys.contains(where: { waiting[$0] != nil }) else { return nil }
    guard var value = read(rule, from: { waiting[$0] ?? present[$0] }) else { return nil }
    if let key = rule.shareKey {
      if waiting[key] == nil { value.share = nil }
      if rule.amountKey.flatMap({ waiting[$0] }) == nil { value.amount = nil }
    }
    return value
  }

  /// How many rules wait for the next trading day.
  public var waitingCount: Int { TradingRule.allCases.filter { waitingValue($0) != nil }.count }

  private func read(_ rule: TradingRule, from text: (String) -> String?) -> RuleValue? {
    let on = rule.switchKey.map { text($0) }
    if let on, on != Self.yes, on != Self.no { return nil }
    guard let amountKey = rule.amountKey else { return RuleValue(amount: nil, isOn: on == Self.yes) }
    guard let amount = text(amountKey).flatMap(Self.decimal) else { return nil }
    let share = rule.shareKey.flatMap { specs[$0] == nil ? nil : text($0) }.flatMap(Self.decimal)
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

  /// The largest amount the bot takes; nil when it names none.
  public func most(_ rule: TradingRule, _ figure: RuleFigure = .amount) -> Decimal? {
    rule.key(figure).flatMap { specs[$0]?.maximum?.value }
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

  /// The amount a person typed ("$5,000", "30"); nil without a digit. Cents are left out, as the
  /// bot counts these rules in whole dollars; `clamped` brings it within bounds.
  public static func typed(_ text: String) -> Decimal? {
    let whole = text.prefix { String($0) != decimalMark }.filter { $0.isASCII && $0.isNumber }
    return whole.isEmpty ? nil : decimal(String(whole))
  }

  /// What setting `rule` to `new` means, by the bot's rules for each setting it changes.
  public func effect(_ rule: TradingRule, _ new: RuleValue) -> RuleEffect {
    .together(drafts(rule, new).map(effect))
  }

  private func effect(_ draft: SettingDraft) -> RuleEffect {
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
    if let key = rule.shareKey, specs[key] != nil, let share = new.share {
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

// MARK: - the history

/// One rule a change moved: `rule` nil for a setting the screen does not offer, whose own words (its
/// key when the bot no longer describes it) are then in `other`.
public struct RuleChangeLine: Hashable, Sendable {
  public let rule: TradingRule?
  public let other: String?
  public let before: RuleValue
  public let after: RuleValue
}

/// One change in the history, newest first on screen.
public struct RulesHistoryEntry: Hashable, Sendable, Identifiable {
  public let id: Int
  public let at: Date
  /// The device's own name; nil when the bot keeps none.
  public let device: String?
  public let lines: [RuleChangeLine]
  /// A line of it still waits for the next trading day.
  public let waits: Bool
  /// It put earlier rules back.
  public let putBack: Bool
  /// The bot could not write it: the rules stayed as they were.
  public let notSaved: Bool
  /// It waited and never started: cancelled, or replaced by a later change.
  public let dropped: Bool
}

/// What putting the rules back as they were before a change would do.
public struct PutBackPlan: Hashable, Sendable {
  public struct Line: Hashable, Sendable {
    public let rule: TradingRule
    public let now: RuleValue
    public let then: RuleValue
    /// `same`: only a waiting change of the rule is cancelled.
    public let effect: RuleEffect
  }

  /// The version the bot goes back to.
  let version: Int
  public let lines: [Line]
  public var effect: RuleEffect { .together(lines.map(\.effect)) }
}

extension TradingRules {
  /// The changes made from an app, newest first. The bot's own entries (a waiting change it wrote
  /// at its start) repeat a change already listed, so they are left out.
  public var history: [RulesHistoryEntry] {
    versions.reversed().compactMap { version in
      guard version.kind != Self.promoted else { return nil }
      let lines = lines(version.changes)
      return lines.isEmpty ? nil : RulesHistoryEntry(id: version.version, at: version.at.date, device: version.deviceName,
        lines: lines, waits: version.isDone && version.changes.contains(where: \.isWaiting),
        putBack: version.kind == Self.rolledBack, notSaved: version.state == Self.notWritten,
        dropped: version.isDone && version.changes.allSatisfy(\.isDropped))
    }
  }

  private func lines(_ changes: [SettingsVersionChangeV1]) -> [RuleChangeLine] {
    var lines: [RuleChangeLine] = []
    var seen: Set<TradingRule> = []
    for change in changes {
      guard change.owner == SettingKey.owner, let rule = TradingRule.holding(change.key) else {
        lines.append(RuleChangeLine(rule: nil, other: specs[change.key]?.words ?? change.key,
          before: Self.plain(change.before), after: Self.plain(change.after)))
        continue
      }
      guard seen.insert(rule).inserted else { continue }
      let mine = Dictionary(changes.filter { rule.keys.contains($0.key) }.map { ($0.key, $0) }) { first, _ in first }
      lines.append(RuleChangeLine(rule: rule, other: nil,
        before: changed(rule) { mine[$0]?.before }, after: changed(rule) { mine[$0]?.after }))
    }
    return lines
  }

  /// The rule as a version recorded it: only the settings it changed.
  private func changed(_ rule: TradingRule, _ text: (String) -> String?) -> RuleValue {
    let amount = rule.amountKey.flatMap(text).flatMap(Self.decimal)
    let on = rule.switchKey.flatMap(text).map { $0 == Self.yes }
    return RuleValue(amount: amount, isOn: on ?? !(rule.zeroIsOff && amount == 0),
      share: rule.shareKey.flatMap(text).flatMap(Self.decimal))
  }

  private static func plain(_ text: String) -> RuleValue {
    RuleValue(amount: decimal(text), isOn: text != no)
  }

  /// What putting the rules back as they were before change `id` does; nil when that change is
  /// not in the history or nothing would move.
  public func putBack(before id: Int) -> PutBackPlan? {
    guard versions.contains(where: { $0.version == id }) else { return nil }
    // The bot goes back only to a version that applied.
    let target = versions.last { $0.version < id && $0.isDone }?.version ?? 0
    let landed = versions.filter { $0.state != Self.notWritten }
    var then: [String: String] = [:]
    for change in landed.filter({ $0.version > target }).flatMap(\.changes) where change.owner == SettingKey.owner {
      if then[change.key] == nil { then[change.key] = change.before }
    }
    for change in landed.filter({ $0.version <= target }).flatMap(\.changes) where then[change.key] != nil {
      if change.owner == SettingKey.owner { then[change.key] = change.after }
    }
    let lines = TradingRule.allCases.compactMap { rule -> PutBackPlan.Line? in
      guard rule.keys.contains(where: { then[$0] != nil }), let now = value(rule),
        let old = read(rule, from: { then[$0] ?? present[$0] }) else { return nil }
      let moved = SettingsMove(effect: .together(rule.keys.compactMap { key in
        then[key].map { effect(SettingDraft(owner: SettingKey.owner, key: key, value: $0)) }
      }), cancels: rule.keys.contains { then[$0] != nil && waiting[$0] != nil })
      guard moved.effect != .same || moved.cancels else { return nil }
      return PutBackPlan.Line(rule: rule, now: now, then: old, effect: moved.effect)
    }
    return lines.isEmpty ? nil : PutBackPlan(version: target, lines: lines)
  }

  /// What a put-back does to one rule: how its value moves and whether a waiting change goes.
  private struct SettingsMove {
    let effect: RuleEffect
    let cancels: Bool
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
  static let below = "<"
  static let promoted = "promote"
  static let rolledBack = "rollback"
  static let notWritten = "not_written"
  static let done = "done"
  static let pending = "pending"
  static let superseded = "superseded"
  /// Before the cents of a typed amount.
  static let decimalMark = "."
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

private extension SettingSpecV1 {
  /// The bot's words for the setting, in the app's language.
  var words: String { Locale.current.language.languageCode == .spanish ? descriptionEs : descriptionEn }
}

private extension SettingsVersionV1 {
  var isDone: Bool { state == TradingRules.done }
}

private extension SettingsVersionChangeV1 {
  var isWaiting: Bool { state == TradingRules.pending }
  var isDropped: Bool { state == TradingRules.superseded }
}
