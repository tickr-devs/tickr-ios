import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// How one live socket ended.
public enum LiveEnd: Error, Equatable, Sendable {
  /// The bot refused the upgrade with this HTTP status (and its `Retry-After`, when it gave one).
  case refused(status: Int, retryAfter: Int?)
  /// The bot closed the socket with this close code.
  case closed(code: Int)
  /// The connection was lost with no close from the bot (network gone, bot restarted, app silent).
  case lost
}

/// One open WebSocket: text frames in and out. Behind a protocol so tests drive the socket.
public protocol LiveWire: Sendable {
  func send(_ text: String) async throws
  /// The next text frame; throws `LiveEnd` once the socket is over.
  func receive() async throws -> String
  /// Close the socket from this side; a `receive` waiting then throws.
  func close()
}

/// Opens live sockets: the upgrade request goes out at once, its answer arrives with the first
/// `receive`.
public protocol LiveDialer: Sendable {
  func open(_ request: URLRequest) -> any LiveWire
}

/// Live sockets of `URLSession` (`URLSessionWebSocketTask`).
public struct SessionDialer: LiveDialer {
  /// The largest frame the app takes: a whole document of any route (a day's flow is the largest).
  static let maximumMessageBytes = 16 * 1024 * 1024

  let session: URLSession

  public init(session: URLSession) {
    self.session = session
  }

  public func open(_ request: URLRequest) -> any LiveWire {
    let task = session.webSocketTask(with: request)
    task.maximumMessageSize = Self.maximumMessageBytes
    task.resume()
    return SessionWire(task: task)
  }
}

struct SessionWire: LiveWire {
  /// The HTTP status of an accepted upgrade.
  static let switchingProtocols = 101

  let task: URLSessionWebSocketTask

  func send(_ text: String) async throws {
    do {
      try await task.send(.string(text))
    } catch {
      throw end()
    }
  }

  func receive() async throws -> String {
    while true {
      let message: URLSessionWebSocketTask.Message
      do {
        message = try await task.receive()
      } catch {
        throw end()
      }
      switch message {
      case .string(let text): return text
      case .data(let data): if let text = String(bytes: data, encoding: .utf8) { return text }
      @unknown default: continue
      }
    }
  }

  func close() {
    task.cancel(with: .normalClosure, reason: nil)
  }

  /// Why the task is over: the bot's close code, else the upgrade's refusal, else a lost link.
  private func end() -> LiveEnd {
    if task.closeCode != .invalid { return .closed(code: task.closeCode.rawValue) }
    if let http = task.response as? HTTPURLResponse, http.statusCode != Self.switchingProtocols {
      let retry = http.value(forHTTPHeaderField: APIClient.retryAfterHeader).flatMap { Int($0) }
      return .refused(status: http.statusCode, retryAfter: retry)
    }
    return .lost
  }
}
