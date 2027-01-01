import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// A recovery of the account started by email, and its cancel from a signed-in device (docs/api.md
// in the bot's repository, GET /signin/recovery and POST /signin/recovery/challenge and /cancel).
extension APIClient {
  /// Path of the account's recovery state; the challenge and the cancel are under it.
  static let recoveryPath = "/signin/recovery"
  static let recoveryChallengePath = "/signin/recovery/challenge"
  static let recoveryCancelPath = "/signin/recovery/cancel"
  /// Body key of a signed challenge, in the cancel and in the other requests a step-up key signs.
  static let challengeKey = "challenge"
  /// First line of the text the step-up key signs for a cancel; the challenge is the second.
  static let recoveryCancelPurpose = "tickr-recovery-cancel"
  /// The refusal of a challenge or a cancel when no recovery is pending: 409 `conflict`.
  static let conflictStatus = 409
  static let conflictCode = "conflict"

  /// Whether a recovery of the account is pending, and when it opens.
  public func accountRecovery() async throws -> SigninRecoveryV1 {
    try await perform(request(path: Self.recoveryPath, body: nil), expect: Self.ok)
  }

  /// A one-use challenge for the cancel. 409 `conflict` when no recovery is pending, so no Face ID
  /// is asked in vain.
  public func recoveryChallenge() async throws -> CommandChallengeV1 {
    try await perform(request(path: Self.recoveryChallengePath, body: Data("{}".utf8)), expect: Self.ok)
  }

  /// The text the step-up key signs for the cancel of `challenge`.
  public static func recoveryCancelText(_ challenge: String) -> String {
    [recoveryCancelPurpose, challenge].joined(separator: "\n")
  }

  /// The one-use cancel token, for the step-up `signature` (DER) of `recoveryCancelText`. Never
  /// resent: after a lost answer the app reads the recovery state again.
  public func recoveryCancel(challenge: String, signature: Data) async throws -> SigninRecoveryCancelV1 {
    let fields = [Self.challengeKey: challenge, Self.signatureKey: signature.base64EncodedString()]
    let body = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
    return try await perform(request(path: Self.recoveryCancelPath, body: body), expect: Self.ok)
  }
}
