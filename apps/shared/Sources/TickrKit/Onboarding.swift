import Foundation

/// GET /account/onboarding: what the signed-in tickr.bot account has seen, on any of its devices
/// and on the site. Display marks only.
public struct OnboardingV1: Codable, Hashable, Sendable {
  /// When the account finished or skipped the first-run tour; nil while it has not.
  public let tourSeenAt: WireTime?
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case tourSeenAt = "tour_seen_at"
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    tourSeenAt = try c.decode(WireTime?.self, forKey: .tourSeenAt)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(tourSeenAt, forKey: .tourSeenAt)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}

extension APIClient {
  /// The account's onboarding marks.
  static let onboardingPath = "/account/onboarding"
  /// Sets the account's tour mark once.
  static let tourSeenPath = "/account/onboarding/tour-seen"

  /// The account's onboarding marks.
  public func onboarding() async throws -> OnboardingV1 {
    try await perform(request(path: Self.onboardingPath, body: nil), expect: Self.ok)
  }

  /// Marks the first-run tour seen on the account; a repeat keeps the first time.
  @discardableResult
  public func markTourSeen() async throws -> OnboardingV1 {
    let body = try JSONSerialization.data(withJSONObject: [String: String]())
    return try await perform(request(path: Self.tourSeenPath, body: body), expect: Self.ok)
  }
}
