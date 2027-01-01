import Foundation

// signin-recovery-v1 (GET /signin/recovery, on the live socket) and signin-recovery-cancel-v1
// (POST /signin/recovery/cancel): a recovery of the account started by email, which the owner's
// signed-in devices can cancel before it opens (docs/api.md).

/// Where a recovery was started from, as the browser reported it; each part is nil when unknown.
public struct RecoveryOriginV1: Codable, Hashable, Sendable {
  /// "Safari"; plain text, shown as it comes.
  public let browser: String?
  /// "macOS"; plain text, shown as it comes.
  public let system: String?

  enum CodingKeys: String, CodingKey { case browser, system }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    browser = try c.decodeNullable(String.self, forKey: .browser)
    system = try c.decodeNullable(String.self, forKey: .system)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encodeNullable(browser, forKey: .browser)
    try c.encodeNullable(system, forKey: .system)
  }
}

/// Whether a recovery of the account is pending; when it opens and where it was started from are
/// nil when none is.
public struct SigninRecoveryV1: Codable, Hashable, Sendable {
  public let pending: Bool
  public let opensAt: WireTime?
  public let startedFrom: RecoveryOriginV1?
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case pending
    case opensAt = "opens_at"
    case startedFrom = "started_from"
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    pending = try c.decode(Bool.self, forKey: .pending)
    opensAt = try c.decodeNullable(WireTime.self, forKey: .opensAt)
    startedFrom = try c.decodeNullable(RecoveryOriginV1.self, forKey: .startedFrom)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(pending, forKey: .pending)
    try c.encodeNullable(opensAt, forKey: .opensAt)
    try c.encodeNullable(startedFrom, forKey: .startedFrom)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}

/// The one-use token the bot releases after the step-up; the app posts it to the sign-in service's
/// recovery cancel. Secret: kept in memory for that one request, never stored or logged.
public struct SigninRecoveryCancelV1: Codable, Hashable, Sendable {
  public let cancel: String
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case cancel
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    cancel = try c.decode(String.self, forKey: .cancel)
  }
}
