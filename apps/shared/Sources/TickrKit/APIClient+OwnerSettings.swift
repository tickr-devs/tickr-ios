import Foundation

// The owner settings (GET /settings/schema, /settings/values, /settings/history, POST
// /settings/apply, /settings/rollback): what the "Trading rules" screens read and change.
extension APIClient {
  /// API paths of the settings: the reads, then the writes.
  static let settingsSchemaPath = "/settings/schema"
  static let settingsValuesPath = "/settings/values"
  static let settingsHistoryPath = "/settings/history"
  static let settingsApplyPath = "/settings/apply"
  static let settingsRollbackPath = "/settings/rollback"
  /// Body keys of an apply and a rollback.
  static let settingsChangesField = "changes"
  static let settingsVersionField = "version"
  static let settingsBaseField = "base"
  static let settingsConfirmedField = "biometric_confirmed"
  /// Keys of one change and of one base digest.
  static let settingOwnerField = "owner"
  static let settingKeyField = "key"
  static let settingValueField = "value"
  static let settingDigestField = "digest"

  /// Every owner setting with its bounds, step and the direction that loosens protection.
  public func settingsSchema() async throws -> SettingsSchemaV1 {
    try await perform(request(path: Self.settingsSchemaPath, body: nil), expect: Self.ok)
  }

  /// Each setting's value now, and the digest of each owner's file a change is made against.
  public func settingsValues() async throws -> SettingsValuesV1 {
    try await perform(request(path: Self.settingsValuesPath, body: nil), expect: Self.ok)
  }

  /// Every settings change the bot recorded, oldest first.
  public func settingsHistory() async throws -> SettingsHistoryV1 {
    try await perform(request(path: Self.settingsHistoryPath, body: nil), expect: Self.ok)
  }

  /// Apply `changes` made against `base`: all of them or none. `confirmed` says the owner passed
  /// this device's check (Face ID, Touch ID, passcode), which a loosening change needs. A refusal
  /// changes nothing and is thrown with its cause.
  func applySettings(_ changes: [SettingDraft], base: [SettingsFileV1], confirmed: Bool) async throws -> SettingsAppliedV1 {
    let items = changes.map {
      [Self.settingOwnerField: $0.owner, Self.settingKeyField: $0.key, Self.settingValueField: $0.value]
    }
    return try await changeSettings(path: Self.settingsApplyPath,
      body: [Self.settingsChangesField: items], base: base, confirmed: confirmed)
  }

  /// Put every setting changed after `version` (0: before the first change) back to its value
  /// then, by the same rules and answers as an apply.
  func rollbackSettings(to version: Int, base: [SettingsFileV1], confirmed: Bool) async throws -> SettingsAppliedV1 {
    try await changeSettings(path: Self.settingsRollbackPath, body: [Self.settingsVersionField: version],
      base: base, confirmed: confirmed)
  }

  private func changeSettings(
    path: String, body: [String: Any], base: [SettingsFileV1], confirmed: Bool
  ) async throws -> SettingsAppliedV1 {
    var body = body
    body[Self.settingsBaseField] = base.map {
      [Self.settingOwnerField: $0.owner, Self.settingDigestField: $0.digest]
    }
    body[Self.settingsConfirmedField] = confirmed
    let data = try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    return try await perform(request(path: path, body: data), expect: Self.ok)
  }
}

/// One setting's new value, as the bot reads it (TOML text).
struct SettingDraft: Hashable, Sendable {
  let owner: String
  let key: String
  let value: String
}
