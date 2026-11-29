import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// How a request that did not get the answer it expected fails (`APIClient.perform`).
extension APIClient {
  /// HTTP status of a request over one of the bot's budgets (with `Retry-After` when it can say).
  static let tooManyRequests = 429
  /// Failures where this device has no network at all, as opposed to a bot that does not answer.
  static let noNetwork: Set<URLError.Code> = [.notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff]

  /// A request that got no answer: a cancelled one stays a cancellation, so callers can tell it
  /// from a failure; no network on this device is told from a bot that does not answer.
  static func transportFailure(_ error: Error) -> Error {
    if error is CancellationError || (error as? URLError)?.code == .cancelled { return CancellationError() }
    if let code = (error as? URLError)?.code, noNetwork.contains(code) {
      return APIError.offline(error.localizedDescription)
    }
    return APIError.unreachable(error.localizedDescription)
  }

  /// An answer with another status than the one expected: the bot's typed refusal (error-v1).
  static func refusal(_ request: URLRequest, http: HTTPURLResponse, data: Data, demo: Bool) -> APIError {
    guard let refusal = try? Wire.decoder().decode(ErrorV1.self, from: data) else {
      return .contract(String(localized: L10n.apiNoErrorBody(http.statusCode)))
    }
    if notServed(request, status: http.statusCode, error: refusal.error, demo: demo) {
      return .notServed(demo: demo)
    }
    if refusal.error == updateRequiredError { return .updateRequired }
    // A budget the bot can say the end of: wait that long (docs/api.md, auth_rate_limited).
    if http.statusCode == tooManyRequests,
      let seconds = http.value(forHTTPHeaderField: retryAfterHeader).flatMap({ Int($0) }) {
      return .limited(cause: refusal.causeText, retryAfter: seconds)
    }
    // The cause in the person's language, so no screen shows the bot's raw words for a known code.
    return .refused(status: http.statusCode, error: refusal.error, cause: refusal.causeText)
  }
}
