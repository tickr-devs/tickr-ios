import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// The Live Activity the bot last pushed (docs/api.md, GET /live-activity), apart from
// APIClient.swift to keep that file within SwiftLint's length limit.
extension APIClient {
  /// Path of the bot's live activity.
  static let liveActivityPath = "/live-activity"

  /// The Live Activity the bot last pushed: its content while one is live, so the phone can show
  /// the same card at once when it has none.
  public func liveActivity() async throws -> LiveActivityV1 {
    try await perform(request(path: Self.liveActivityPath, body: nil), expect: Self.ok)
  }
}
