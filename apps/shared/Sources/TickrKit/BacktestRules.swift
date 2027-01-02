import Foundation

/// A set of rules being looked at or changed: what is on, in the order of the limits. Every change
/// stays within what the bot accepts, so a set made here is never refused for its numbers.
public struct BacktestRules: Hashable, Sendable {
  /// The value of a rule that is only on or off.
  static let on = "true"
  /// The buying hours and the time everything is sold, which must come in this order.
  static let fromTime = BacktestRule.fromTime.rawValue
  static let toTime = BacktestRule.toTime.rawValue
  static let flatTime = BacktestRule.flatTime.rawValue

  public private(set) var rules: [BacktestRuleV1]

  public init(_ rules: [BacktestRuleV1]) {
    self.rules = rules
  }

  /// The rule's value, nil while it is off.
  public func value(_ limit: BacktestLimitV1) -> String? { value(limit.group, limit.rule) }

  public func value(_ group: BacktestRuleGroup, _ rule: String) -> String? {
    rules.first { $0.group == group && $0.rule == rule }?.value
  }

  public func isOn(_ limit: BacktestLimitV1) -> Bool { value(limit) != nil }

  /// Buys or sells by the two averages, so the chart draws them.
  public var usesAverages: Bool {
    value(.entry, BacktestRule.trendUp.rawValue) != nil || value(.exit, BacktestRule.trendDown.rawValue) != nil
  }

  /// The same rules, however their numbers are written ("10" and "10.0").
  public func matches(_ other: BacktestRules) -> Bool {
    func plain(_ rules: [BacktestRuleV1]) -> Set<BacktestRuleV1> {
      Set(rules.map { rule in
        let number = Self.number(rule.value).map { "\($0)" }
        return BacktestRuleV1(group: rule.group, rule: rule.rule, value: number ?? rule.value)
      })
    }
    return plain(rules) == plain(other.rules)
  }

  /// Turns an optional rule on, at the value it starts with, or off. A number sent without a start
  /// stays off: there is no value to give it.
  public func switched(_ limit: BacktestLimitV1, on: Bool, limits: [BacktestLimitV1]) -> BacktestRules {
    guard limit.optional, on != isOn(limit) else { return self }
    guard on else { return setting(limit, nil, limits: limits) }
    guard let start = limit.start ?? (limit.unit == .flag ? Self.on : nil) else { return self }
    return setting(limit, start, limits: limits)
  }

  /// The rule's value `steps` on (back when negative), kept within its limits.
  public func stepped(_ limit: BacktestLimitV1, by steps: Int, limits: [BacktestLimitV1]) -> BacktestRules {
    guard let now = value(limit), let next = Self.stepped(now, limit, by: steps) else { return self }
    return setting(limit, next, limits: limits)
  }

  /// `text` as typed by a person, kept within the limits; nil when it is no value of this rule.
  public func typed(_ limit: BacktestLimitV1, _ text: String, limits: [BacktestLimitV1]) -> BacktestRules? {
    guard isOn(limit), limit.unit != .flag, let value = Self.amount(Self.plain(text), limit.unit)
    else { return nil }
    return setting(limit, Self.text(Self.kept(value, limit), limit.unit), limits: limits)
  }

  /// Whether a step in that direction changes the value.
  public func canStep(_ limit: BacktestLimitV1, by steps: Int) -> Bool {
    guard let now = value(limit), let next = Self.stepped(now, limit, by: steps) else { return false }
    return Self.amount(next, limit.unit) != Self.amount(now, limit.unit)
  }

  /// What differs from `other`, in the order of the limits: the rule, its value there and here.
  public func changes(from other: BacktestRules, limits: [BacktestLimitV1]) -> [BacktestChange] {
    limits.compactMap { limit in
      let old = other.value(limit), new = value(limit)
      let same = old == new || Self.number(old ?? "") != nil && Self.number(old ?? "") == Self.number(new ?? "")
      return same ? nil : BacktestChange(limit: limit, old: old, new: new)
    }
  }

  private func setting(_ limit: BacktestLimitV1, _ value: String?, limits: [BacktestLimitV1]) -> BacktestRules {
    var changed = rules.filter { !($0.group == limit.group && $0.rule == limit.rule) }
    if let value { changed.append(BacktestRuleV1(group: limit.group, rule: limit.rule, value: value)) }
    let order = Dictionary(limits.enumerated().map { ("\($1.group.rawValue).\($1.rule)", $0) },
      uniquingKeysWith: { first, _ in first })
    changed.sort { order["\($0.group.rawValue).\($0.rule)"] ?? 0 < order["\($1.group.rawValue).\($1.rule)"] ?? 0 }
    return BacktestRules(changed).inOrder(after: limit, limits: limits)
  }

  /// The bot takes first buy ≤ last buy < everything sold: a time the person did not touch
  /// gives way to the one they did, and stays where it was while the order holds.
  private func inOrder(after touched: BacktestLimitV1, limits: [BacktestLimitV1]) -> BacktestRules {
    guard touched.unit == .time,
      let from = limits.first(where: { $0.group == .entry && $0.rule == Self.fromTime }),
      let to = limits.first(where: { $0.group == .entry && $0.rule == Self.toTime }),
      let flat = limits.first(where: { $0.group == .exit && $0.rule == Self.flatTime }),
      var first = value(from).flatMap(Self.minutes), var last = value(to).flatMap(Self.minutes),
      var end = value(flat).flatMap(Self.minutes) else { return self }
    let gap = flat.step.flatMap { Int($0) } ?? 1
    switch touched.rule {
    case Self.fromTime:
      last = max(last, first)
      if end <= last { end = last + gap }
    case Self.toTime:
      first = min(first, last)
      if end <= last { end = last + gap }
    default:
      if last >= end { last = end - gap }
      first = min(first, last)
    }
    // The end of the day may leave no room: then the buying hours end earlier.
    end = Int(Self.kept(Decimal(end), flat).int)
    if last >= end { last = end - gap }
    first = min(first, last)
    return replacing(from, first).replacing(to, last).replacing(flat, end)
  }

  private func replacing(_ limit: BacktestLimitV1, _ minute: Int) -> BacktestRules {
    BacktestRules(rules.map { rule in
      guard rule.group == limit.group, rule.rule == limit.rule else { return rule }
      return BacktestRuleV1(group: rule.group, rule: rule.rule, value: Self.text(Decimal(minute), .time))
    })
  }

  // MARK: Values

  /// The next value on the rule's own grid: a value between two steps (set elsewhere) goes to the
  /// nearer one in that direction first. Large amounts take larger steps.
  private static func stepped(_ now: String, _ limit: BacktestLimitV1, by steps: Int) -> String? {
    guard steps != 0, let value = amount(now, limit.unit), let step = limit.step.flatMap(number), step > 0
    else { return nil }
    let stride = step * Decimal(pace(value, step: step, unit: limit.unit, up: steps > 0))
    let places = value / stride
    let whole = steps > 0 ? places.floored : places.ceiled
    return text(kept((whole + Decimal(steps)) * stride, limit), limit.unit)
  }

  /// Steps one press takes: more for an amount of many steps, so a large one is reached in a few.
  static let paces = [(steps: 200, pace: 20), (steps: 40, pace: 5)]

  private static func pace(_ value: Decimal, step: Decimal, unit: BacktestUnit, up: Bool) -> Int {
    guard unit == .usd else { return 1 }
    // Going down from a mark takes the steps below it.
    let steps = value / step - (up ? 0 : 1)
    return paces.first { steps >= Decimal($0.steps) }?.pace ?? 1
  }

  private static func kept(_ value: Decimal, _ limit: BacktestLimitV1) -> Decimal {
    let low = limit.low.flatMap { amount($0, limit.unit) } ?? value
    let high = limit.high.flatMap { amount($0, limit.unit) } ?? value
    let whole = limit.unit == .count || limit.unit == .minutes
    return min(max(whole ? value.rounded : value, low), high)
  }

  /// The value as a number; a time as its minute of the day.
  static func amount(_ text: String, _ unit: BacktestUnit) -> Decimal? {
    unit == .time ? minutes(text).map { Decimal($0) } : number(text)
  }

  static func text(_ value: Decimal, _ unit: BacktestUnit) -> String {
    guard unit == .time else { return "\(value)" }
    let minute = value.int, hour = minute / minutesPerHour
    return "\(pair(hour)):\(pair(minute % minutesPerHour))"
  }

  /// Minutes in an hour and hours in a day (unit factors).
  static let minutesPerHour = 60
  static let hoursPerDay = 24

  private static func pair(_ number: Int) -> String { number < pairFrom ? "0\(number)" : String(number) }
  /// The first number written with two digits.
  private static let pairFrom = 10

  /// The hour and the minute of a clock time.
  private static let clockParts = 2

  /// "9:35" and "09:35" as the minute of the day.
  static func minutes(_ text: String) -> Int? {
    let parts = text.split(separator: ":", omittingEmptySubsequences: false)
    guard parts.count == clockParts, parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
      let hour = Int(parts[0]), let minute = Int(parts[1]),
      (0..<hoursPerDay).contains(hour), (0..<minutesPerHour).contains(minute) else { return nil }
    return hour * minutesPerHour + minute
  }

  /// What a person typed, as the bot writes numbers: a comma before groups of three digits parts
  /// thousands ("10,000"), any other single one stands before the decimals ("12,5", "0,125").
  private static func plain(_ text: String) -> String {
    if Wire.matches(thousands, text) { return text.filter { $0 != comma } }
    return text.count { $0 == comma } == 1 && !text.contains(point) ? String(text.map { $0 == comma ? point : $0 }) : text
  }
  private static let thousands = "^[1-9][0-9]{0,2}(,[0-9]{3})+(\\.[0-9]+)?$"
  private static let comma: Character = ","
  private static let point: Character = "."

  /// A plain number; nil for anything else ("09:35", "true", "1e3", "1.2.3", "-5").
  static func number(_ text: String) -> Decimal? {
    guard let number = try? DecimalString(text), !number.isNegative else { return nil }
    return number.value
  }
}

/// One rule that differs between two sets; nil where it is off.
public struct BacktestChange: Hashable, Sendable {
  public let limit: BacktestLimitV1
  public let old: String?
  public let new: String?
}

extension Decimal {
  private func rounded(_ mode: NSDecimalNumber.RoundingMode) -> Decimal {
    var value = self, result = Decimal()
    NSDecimalRound(&result, &value, 0, mode)
    return result
  }

  var floored: Decimal { rounded(.down) == self || self >= 0 ? rounded(.down) : rounded(.down) - 1 }
  var ceiled: Decimal { floored == self ? self : floored + 1 }
  var rounded: Decimal { rounded(.plain) }
  var int: Int { NSDecimalNumber(decimal: rounded(.down)).intValue }
}
