import Foundation
import Synchronization
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// How the API client gets an answer: over HTTP from the bot's API (`URLSession`), or from the demo
/// day the apps carry (`DemoSource`), which never touches the network.
public protocol APITransport: Sendable {
  /// The answer to `request`: its body and its HTTP response.
  func response(to request: URLRequest) async throws -> (Data, URLResponse)
  /// The answer to `request`, as `response(to:)`, for a request that must be sent at most once:
  /// a failure before any byte of it left this device throws `UnsentRequest`, so the caller knows
  /// the bot never saw it. Any other failure may have reached the bot.
  func answerOnce(to request: URLRequest) async throws -> (Data, URLResponse)
}

extension APITransport {
  /// Without a byte count every failure may have reached the bot.
  public func answerOnce(to request: URLRequest) async throws -> (Data, URLResponse) {
    try await response(to: request)
  }
}

/// A request that failed before any byte of it left this device (its every connection attempt
/// sent no request header or body byte), so it reached no one and may be sent again.
public struct UnsentRequest: Error, Equatable, Sendable {
  public let error: URLError

  public init(_ error: URLError) {
    self.error = error
  }
}

extension URLSession: APITransport {
  public func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    try await data(for: request)
  }

  /// A connection the system kept open while the app was suspended may be dead when the app
  /// comes back: the first request on it fails at once (connection lost) with nothing written.
  /// The task's metrics count the request bytes each attempt wrote; none at all is `UnsentRequest`.
  public func answerOnce(to request: URLRequest) async throws -> (Data, URLResponse) {
    let probe = SentBytesProbe()
    do {
      return try await data(for: request, delegate: probe)
    } catch let error as URLError where probe.sentNothing {
      throw UnsentRequest(error)
    }
  }
}

/// Collects a task's metrics: how many request bytes its attempts wrote.
final class SentBytesProbe: NSObject, URLSessionTaskDelegate, Sendable {
  /// Request header and body bytes written by every attempt; nil until the metrics arrive, and
  /// then nothing is known to be unsent.
  private let written = Mutex<Int64?>(nil)

  /// Whether the metrics arrived and show no request byte written by any attempt.
  var sentNothing: Bool { written.withLock { $0 == .zero } }

  func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
    let bytes = metrics.transactionMetrics.reduce(Int64.zero) {
      $0 + $1.countOfRequestHeaderBytesSent + $1.countOfRequestBodyBytesSent
    }
    written.withLock { $0 = bytes }
  }
}

/// The transport for the bot's address before this device signed in: it sends nothing and every
/// request fails as `BotSessionError.signInAgain`, so no tokenless read reaches the bot (whose
/// limit on failed token checks would lock this network out).
public struct SignInFirst: APITransport {
  public init() {}

  public func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    throw BotSessionError.signInAgain
  }
}
