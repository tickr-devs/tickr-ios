import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension APIClient {
  /// `request` with the signed-in device's current access token (renewed first when it has run
  /// out) at the account's own bot, and that token; `request` as it is without a session.
  func signed(_ request: URLRequest) async throws -> (URLRequest, String?) {
    guard let session else { return (request, nil) }
    let access = try await session.access()
    var request = try access.bot.map { try BotAddress.moved(request, to: $0) } ?? request
    request.setValue("\(Self.bearerScheme) \(access.token)", forHTTPHeaderField: Self.authorizationHeader)
    return (request, access.token)
  }

  /// The answer to `request`. A command is sent once: whether it left is the caller's. A read
  /// that lost its connection before writing a byte (a connection that died while the app was
  /// suspended fails so on its first request) reached no one and is sent once more at once, on a
  /// new connection; any other unsent failure (no network, no host) would only fail again. A
  /// read cut by a suspension itself is read again by `perform` once the app is in front.
  func answer(_ request: URLRequest) async throws -> (Data, URLResponse) {
    guard request.httpMethod == Self.get else { return try await transport.response(to: request) }
    do {
      return try await transport.answerOnce(to: request)
    } catch let unsent as UnsentRequest {
      guard unsent.error.code == .networkConnectionLost else { throw unsent.error }
      do {
        return try await transport.answerOnce(to: request)
      } catch let again as UnsentRequest {
        throw again.error
      }
    }
  }
}
