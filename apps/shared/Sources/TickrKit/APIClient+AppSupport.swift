import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// The oldest app build the bot serves (docs/api.md, "App builds"), apart from APIClient.swift to
// keep that file within SwiftLint's length limit.
extension APIClient {
  /// Path of the minimum builds' read; the bot answers it without a token.
  static let appSupportPath = "/app-support"
  /// error-v1 `error` of a request from a build older than the bot serves (409).
  static let updateRequiredError = "app_update_required"

  /// The oldest build per platform the bot serves. Answered without a token, so it is read
  /// before sign-in too; it writes nothing at the bot.
  public func appSupport() async throws -> AppSupportV1 {
    try await perform(request(path: Self.appSupportPath, body: nil), expect: Self.ok)
  }

  /// Names this app's build on `request` (the `Tickr-App` header); a test host names none.
  static func nameBuild(_ request: inout URLRequest, _ build: AppBuild? = .main) {
    guard let build else { return }
    request.setValue(build.headerValue, forHTTPHeaderField: AppBuild.header)
  }
}
