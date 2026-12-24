import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// The devices signed in to this account (docs/api.md, GET and DELETE /devices).
extension APIClient {
  /// Path of the account's sign-ins.
  static let devicesPath = "/devices"
  /// Query item name of the one sign-in a DELETE ends.
  static let deviceQuery = "id"
  /// Query item name of a DELETE that ends every sign-in but the caller's.
  static let othersQuery = "others"
  /// The value `othersQuery` takes.
  static let othersOn = "1"

  /// The account's sign-ins, this device's first.
  public func devices() async throws -> DevicesV1 {
    try await perform(request(path: Self.devicesPath, body: nil), expect: Self.ok)
  }

  /// Signs one other device out. The bot refuses this device's own id (`signOut()` is for that).
  public func signOutDevice(_ id: String) async throws {
    try await endSessions(query: (Self.deviceQuery, id))
  }

  /// Signs every device of the account out but this one.
  public func signOutOtherDevices() async throws {
    try await endSessions(query: (Self.othersQuery, Self.othersOn))
  }

  private func endSessions(query: (String, String)) async throws {
    let request = request(path: Self.devicesPath, query: [query], method: Self.delete, body: nil)
    let _: Empty = try await perform(request, expect: Self.noContent)
  }
}
