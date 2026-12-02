import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension APIClient {
  /// The answer to `request`. A command is sent once: whether it left is the caller's. A read
  /// cut because the app went to the background meanwhile (`AppForeground`) is sent once more as
  /// soon as the app is in front again; a read whose attempt wrote no byte (a connection that
  /// died while the app was suspended fails so on its first request) reached no one and is sent
  /// once more at once, on a new connection.
  func answer(_ request: URLRequest) async throws -> (Data, URLResponse) {
    guard request.httpMethod == Self.get else { return try await transport.response(to: request) }
    let foreground = Container.shared.appForeground()
    let leaves = foreground.count
    do {
      return try await read(request)
    } catch where foreground.leftSince(leaves) && !(error is CancellationError) {
      try await foreground.inFront()
      return try await read(request)
    }
  }

  /// One read, sent again at once when its first attempt wrote no byte.
  private func read(_ request: URLRequest) async throws -> (Data, URLResponse) {
    do {
      return try await transport.answerOnce(to: request)
    } catch is UnsentRequest {
      do {
        return try await transport.answerOnce(to: request)
      } catch let again as UnsentRequest {
        throw again.error
      }
    }
  }
}
