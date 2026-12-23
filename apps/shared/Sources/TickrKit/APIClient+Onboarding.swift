import Foundation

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
