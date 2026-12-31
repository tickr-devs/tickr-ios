import Foundation
@testable import TickrKit

/// The settings documents of a bot with every rule, as the bot writes them.
enum Rules {
  /// One setting of the bot's schema and its value.
  struct Setting {
    let key: String
    let value: String
    let loosens: String
    var minimum: String?
    var inclusive = true
    var kind = "decimal"
    var applies = "at_once"
    var maximum: String?
    var step = "1"
  }

  /// One key a version of the history moved.
  struct Change {
    let key: String
    let before: String
    let after: String
    let state: String
    let owner: String

    init(_ key: String, _ before: String, _ after: String, _ state: String, owner: String = "platform") {
      (self.key, self.before) = (key, before)
      (self.after, self.state) = (after, state)
      self.owner = owner
    }
  }

  static let day = "2026-11-17T09:00:00.000Z"

  static let settings: [Setting] = [
    Setting(key: "risk.planned_loss_usd", value: "50", loosens: "raise", minimum: "0", inclusive: false),
    Setting(key: "risk.position_notional_cap_usd", value: "1000", loosens: "raise", minimum: "0", inclusive: false),
    Setting(key: "risk.max_daily_loss_usd", value: "5000", loosens: "raise", minimum: "0", inclusive: false),
    Setting(key: "risk.planned_loss_percent", value: "0", loosens: "raise_or_off", minimum: "0", maximum: "100", step: "0.1"),
    Setting(key: "risk.position_notional_cap_percent", value: "0", loosens: "raise_or_off", minimum: "0", maximum: "100",
      step: "0.1"),
    Setting(key: "risk.max_daily_loss_percent", value: "0", loosens: "raise_or_off", minimum: "0", maximum: "100",
      step: "0.1"),
    Setting(key: "risk.max_weekly_loss_usd", value: "0", loosens: "raise_or_off", minimum: "0"),
    Setting(key: "risk.max_open_positions", value: "20", loosens: "raise", minimum: "1", maximum: "20"),
    Setting(key: "risk.stop_out_streak_limit", value: "0", loosens: "raise_or_off", minimum: "0"),
    Setting(key: "risk.min_daily_room_usd", value: "25", loosens: "lower", minimum: "0"),
    Setting(key: "session.premarket_enabled", value: "true", loosens: "raise", kind: "bool", applies: "next_session"),
    Setting(key: "session.postmarket_enabled", value: "true", loosens: "raise", kind: "bool", applies: "next_session"),
  ]

  static func spec(_ setting: Setting) -> [String: Any] {
    ["owner": "platform", "key": setting.key, "kind": setting.kind, "unit": "usd", "group": "risk",
      "description_en": "Words", "description_es": "Palabras", "applies": setting.applies,
      "loosens": setting.loosens, "needs_face_id": true, "requires_retraining": false,
      "minimum": setting.minimum ?? NSNull(), "minimum_inclusive": setting.inclusive,
      "maximum": setting.maximum ?? NSNull(),
      "step": setting.minimum == nil ? NSNull() : setting.step]
  }

  /// A strategy's setting the bot describes too.
  static let strategy = "price-action-v3"
  static let strategyKey = "exit.trail_atr"

  static func limit(_ left: String, _ compare: String, _ right: String) -> [String: Any] {
    ["owner": "platform", "name": "room", "left": left, "compare": compare, "right": right,
      "description_en": "Words", "description_es": "Palabras"]
  }

  /// `limits`: rules between settings beside the daily room's; `words`: fields to replace in a
  /// setting's description, by its key.
  static func schema(limits: [[String: Any]] = [], words: [String: [String: Any]] = [:]) throws -> Data {
    var specs = settings.map { spec($0).merging(words[$0.key] ?? [:]) { $1 } }
    var trail = spec(Setting(key: strategyKey, value: "2", loosens: "never", minimum: "0", applies: "when_flat"))
    trail["owner"] = strategy
    trail["description_en"] = "Trail words"
    trail["description_es"] = "Trail words"
    specs.append(trail)
    let room = limit("risk.min_daily_room_usd", "<", "risk.max_daily_loss_usd")
    return try JSONSerialization.data(withJSONObject: ["api_version": 1, "settings": specs, "rules": [room] + limits]
      as [String: Any])
  }

  static func values(_ changed: [String: String] = [:], without: String? = nil) throws -> Data {
    var all = Dictionary(uniqueKeysWithValues: settings.map { ($0.key, $0.value) })
    all.merge(changed) { $1 }
    let items: [[String: Any]] = all.map {
      ["owner": "platform", "key": $0.key, "value": $0.key == without ? NSNull() : $0.value]
    } + [["owner": strategy, "key": strategyKey, "value": "2"]]
    return try JSONSerialization.data(withJSONObject: ["api_version": 1, "next_day_opens_at": day, "values": items,
      "files": [["owner": "platform", "file": "config/bot.toml", "digest": "d1"],
        ["owner": "price-action-v3", "file": "strategy.toml", "digest": "d2"]]] as [String: Any])
  }

  static func version(
    _ number: Int, _ changes: [Change], kind: String = "apply", state: String = "done", device: String? = "iPhone"
  ) -> [String: Any] {
    ["version": number, "kind": kind, "at": "2026-11-16T1\(number):00:00.000Z", "device": "phone",
      "device_name": device ?? NSNull(), "biometric_confirmed": false, "rollback_to": NSNull(), "state": state,
      "files": [Any](), "changes": changes.map {
        ["owner": $0.owner, "key": $0.key, "before": $0.before, "after": $0.after, "applies": "at_once",
          "state": $0.state, "effective_after": NSNull(), "settled_by": NSNull()] as [String: Any]
      }]
  }

  static func history(_ versions: [[String: Any]] = []) throws -> Data {
    try JSONSerialization.data(withJSONObject: ["api_version": 1, "versions": versions] as [String: Any])
  }

  /// The account document the bot wrote at `readAt`, with `limits` in force; nil as an older bot has it.
  static func account(readAt: String = "2026-11-16T15:00:00.000Z", limits: Any?) throws -> AccountV1 {
    var object = try JSONSerialization.jsonObject(with: fixture("account-v1.json")) as? [String: Any] ?? [:]
    object["read_at"] = readAt
    object["limits_in_force"] = limits
    return try Wire.decoder().decode(AccountV1.self, from: JSONSerialization.data(withJSONObject: object))
  }

  static func read(
    _ changed: [String: String] = [:], without: String? = nil, versions: [[String: Any]] = [],
    limits: [[String: Any]] = [], words: [String: [String: Any]] = [:]
  ) throws -> TradingRules {
    let decoder = Wire.decoder()
    return try TradingRules(schema: decoder.decode(SettingsSchemaV1.self, from: schema(limits: limits, words: words)),
      values: decoder.decode(SettingsValuesV1.self, from: values(changed, without: without)),
      history: decoder.decode(SettingsHistoryV1.self, from: history(versions)))
  }
}
