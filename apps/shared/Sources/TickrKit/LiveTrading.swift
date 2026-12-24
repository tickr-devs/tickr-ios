import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// The three requests that turn live trading on and off (docs/api.md in the
// bot's repository, "Live trading").

extension LiveIntentV1 {
  /// Whether `other` asks the owner to confirm the same thing: the purpose and the limits read.
  func asksTheSame(as other: LiveIntentV1) -> Bool {
    environment == other.environment && confirms == other.confirms && limits == other.limits
      && nextLimits == other.nextLimits && nextFrom == other.nextFrom && changed == other.changed
  }
}

extension APIClient {
  /// Paths of the three requests (docs/api.md).
  static let liveIntentPath = "/live-trading/intent"
  static let liveConfirmPath = "/live-trading/confirm"
  static let liveOffPath = "/live-trading/off"
  /// Body keys of the three requests.
  static let environmentKey = "environment"
  static let intentIDKey = "intent_id"
  static let signatureKey = "signature"
  /// error-v1 `error` of a request that needs a step-up key this sign-in has not, or one Apple has
  /// not confirmed: only a new sign-in on this device changes that.
  static let stepUpNeeded = "biometric_required"

  /// What there is to confirm in `environment` now. Changes nothing at the bot.
  public func liveIntent(environment: String) async throws -> LiveIntentV1 {
    try await live(Self.liveIntentPath, [Self.environmentKey: environment])
  }

  /// Turns live trading on, or takes its changed limits, by the step-up `signature` (DER) of the
  /// intent's text. Never resent: after a lost answer the app reads GET /broker.
  public func confirmLive(_ intent: LiveIntentV1, signature: Data) async throws -> BrokerV1 {
    try await live(Self.liveConfirmPath, [
      Self.environmentKey: intent.environment, Self.intentIDKey: intent.intentID,
      Self.signatureKey: signature.base64EncodedString(),
    ])
  }

  /// Turns live trading off: no new trades, and open ones end by the normal rules.
  public func turnLiveOff(environment: String) async throws -> BrokerV1 {
    try await live(Self.liveOffPath, [Self.environmentKey: environment])
  }

  private func live<Answer: Decodable>(_ path: String, _ fields: [String: String]) async throws -> Answer {
    let body = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
    return try await perform(request(path: path, body: body), expect: Self.ok)
  }
}
