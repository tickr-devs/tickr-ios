import Foundation

// What the owner changed in the trading rules, and what putting them back would do.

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
        let id = SettingID(change.owner, change.key)
        lines.append(RuleChangeLine(rule: nil, other: described[id]?.words ?? change.key,
          before: Self.plain(change.before), after: Self.plain(change.after)))
        continue
      }
      guard seen.insert(rule).inserted else { continue }
      let mine = Dictionary(changes.filter { $0.owner == SettingKey.owner && rule.keys.contains($0.key) }
        .map { ($0.key, $0) }) { first, _ in first }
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
  /// not in the history, nothing would move, or a setting this screen does not show would.
  public func putBack(before id: Int) -> PutBackPlan? {
    guard let (target, all) = goingBack(before: id), !movesOthers(all) else { return nil }
    let then = Dictionary(uniqueKeysWithValues: all.filter { $0.key.owner == SettingKey.owner }
      .map { ($0.key.key, $0.value) })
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

  /// Whether going back before change `id` would also move a setting this screen does not show. The
  /// bot puts back every setting changed since, so such a put-back is never offered here.
  public func putBackMovesOthers(before id: Int) -> Bool { goingBack(before: id).map { movesOthers($0.then) } ?? false }

  /// The version the bot would go back to, and every setting it would set, as the bot works it out:
  /// the value at that version, else the one before its first later change.
  private func goingBack(before id: Int) -> (target: Int, then: [SettingID: String])? {
    guard versions.contains(where: { $0.version == id }) else { return nil }
    // The bot goes back only to a version that applied.
    let target = versions.last { $0.version < id && $0.isDone }?.version ?? 0
    let landed = versions.filter { $0.state != Self.notWritten }
    var then: [SettingID: String] = [:]
    for change in landed.filter({ $0.version > target }).flatMap(\.changes) where then[change.id] == nil {
      then[change.id] = change.before
    }
    for change in landed.filter({ $0.version <= target }).flatMap(\.changes) where then[change.id] != nil {
      then[change.id] = change.after
    }
    return (target, then)
  }

  private func movesOthers(_ then: [SettingID: String]) -> Bool {
    let pending = Set(versions.filter(\.isDone).flatMap(\.changes).filter(\.isWaiting).map(\.id))
    return then.contains { id, value in
      if id.owner == SettingKey.owner, let rule = TradingRule.holding(id.key), offers(rule), understands(id.key) {
        return false
      }
      return pending.contains(id) || !Self.same(held[id], value)
    }
  }

  /// Whether the bot holds `drafts`, each in force or waiting for its day.
  func holds(_ drafts: [SettingDraft]) -> Bool {
    drafts.allSatisfy { Self.same(waiting[$0.key] ?? present[$0.key], $0.value) }
  }

  /// Two values as the bot compares them: "5000" and "5000.0" are one.
  private static func same(_ held: String?, _ value: String) -> Bool {
    guard let held else { return false }
    if let one = number(held), let other = number(value) { return one == other }
    return held == value
  }

  /// What a put-back does to one rule: how its value moves and whether a waiting change goes.
  private struct SettingsMove {
    let effect: RuleEffect
    let cancels: Bool
  }
}
