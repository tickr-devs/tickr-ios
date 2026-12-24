import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Signing a device in and out at the bot (docs/api.md, POST/DELETE /session, POST /session/refresh).
extension APIClient {
  /// Body keys of a sign-in's step-up key and Apple's proof of it.
  static let stepUpKeyKey = "step_up_key"
  static let attestationKey = "step_up_attestation"
  static let attestationIDKey = "key_id"
  static let attestationObjectKey = "object"

  /// Trade a tickr.bot grant (`AccountSignIn`) for this device's own token pair (`BotSession`),
  /// naming the device for the bot's device list (`DeviceHeaders`).
  /// Sent without a token; a grant works once, for a minute, and a refused one is thrown as
  /// `APIError.refused` (401 `unauthorized`, with the check that failed as its cause).
  /// `stepUp` is this device's Face ID or Touch ID key for live trading, if it keeps one.
  public func signIn(grant: String, name: String, stepUp: StepUpProof? = nil) async throws -> SessionV1 {
    var fields: [String: Any] = [Self.grantKey: grant, Self.nameKey: name]
    fields[Self.stepUpKeyKey] = stepUp?.keyText
    fields[Self.attestationKey] = stepUp?.attestation.map {
      [Self.attestationIDKey: $0.keyID, Self.attestationObjectKey: $0.object.base64EncodedString()]
    }
    let body = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
    var signIn = request(path: Self.sessionPath, body: body)
    DeviceHeaders.current.name(&signIn)
    return try await perform(signIn, expect: Self.ok)
  }

  /// Sign this device out: the bot revokes the token this client carries.
  public func signOut() async throws {
    var signOut = request(path: Self.sessionPath, body: nil)
    signOut.httpMethod = Self.delete
    let _: Empty = try await perform(signOut, expect: Self.noContent)
  }

  /// POST /session/refresh: the refresh token buys a new pair and is retired. Names the device
  /// (`DeviceHeaders`, so the device list stays current). Sent without a bearer token and never
  /// resent (`BotSession` decides what a failure means).
  func refreshRequest(refreshToken: String) throws -> URLRequest {
    let body = try JSONSerialization.data(withJSONObject: [Self.refreshTokenKey: refreshToken])
    var refresh = request(path: Self.refreshPath, body: body)
    DeviceHeaders.current.name(&refresh)
    return refresh
  }
}
