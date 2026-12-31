import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Reads and commands as request frames, answered as the HTTP response their route would give.
extension LiveSocket: APITransport {
  public func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    guard let url = request.url, let path = await route(of: url), !Self.httpRoutes.contains(url.path),
      let method = request.httpMethod.flatMap(LiveMethod.init(rawValue:)) else {
      return try await http.response(to: request)
    }
    guard method == .get else { return try await exchange(request, url: url, path: path, method: method) }
    // A read whose socket was found dead on its way (the app back from a suspension that ended the
    // connection) asks once more on the next socket: a read changes nothing, and the next socket
    // has said hello, so no try goes out without a token.
    do {
      return try await exchange(request, url: url, path: path, method: method)
    } catch let error as URLError where error.code == .networkConnectionLost {
      return try await exchange(request, url: url, path: path, method: method)
    }
  }

  /// One read or command on the current socket, once it said hello.
  private func exchange(
    _ request: URLRequest, url: URL, path: String, method: LiveMethod
  ) async throws -> (Data, URLResponse) {
    launch()
    try await ready()
    guard let dialed, BotAddress.same(dialed, url) else {
      leaveEarlierBot()
      throw URLError(.notConnectedToInternet)
    }
    if method == .get, let watch = watched().first(where: { $0.path == path }) {
      if !confirmed.contains(watch.name) { try await firstDoc(watch.name) }
      if confirmed.contains(watch.name), let held = docs[watch.name] {
        return try answer(url, status: held.doc.status, retryAfter: nil, body: held.doc.body)
      }
    }
    let body = try request.httpBody.map { try Wire.decoder().decode(JSONValue.self, from: $0) }
    let id = nextId(Self.requestPrefix)
    let frame = LiveRequestV1(id: id, method: method, path: path,
      key: request.value(forHTTPHeaderField: APIClient.idempotencyKeyHeader), body: body)
    let data = try Wire.encoder().encode(frame)
    guard let text = String(bytes: data, encoding: .utf8) else { throw URLError(.cannotDecodeContentData) }
    let reply = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<LiveReplyV1, any Error>) in
      replies[id] = continuation
      let socket = sockets
      Task { await self.transmit(text, failing: id, socket: socket) }
    }
    return try answer(url, status: reply.status, retryAfter: reply.retryAfterSeconds, body: reply.body)
  }

  /// The socket is still open to an earlier sign-in's bot, which takes nothing of this one's: close
  /// it, so the run dials the bot of the current sign-in, and forget the documents it sent.
  private func leaveEarlierBot() {
    wire?.close()
    docs = [:]
    confirmed = []
    builds = [:]
  }

  /// A request sent while the socket is down never left this device.
  public func answerOnce(to request: URLRequest) async throws -> (Data, URLResponse) {
    do {
      return try await response(to: request)
    } catch let error as URLError where error.code == .notConnectedToInternet {
      throw UnsentRequest(error)
    }
  }

  /// The route with its query as the URL carries them, when `url` is under the address of the
  /// signed-in account's bot.
  private func route(of url: URL) async -> String? {
    let bot = await session.bot() ?? baseURL
    return BotAddress.same(url, bot) ? Self.route(of: url) : nil
  }

  /// The route of `url` with its query, as a request frame and a watch name it.
  static func route(of url: URL) -> String {
    guard let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.path }
    return parts.percentEncodedQuery.map { "\(parts.percentEncodedPath)?\($0)" } ?? parts.percentEncodedPath
  }

  private func answer(_ url: URL, status: Int, retryAfter: Int?, body: JSONValue) throws -> (Data, URLResponse) {
    let headers = retryAfter.map { [APIClient.retryAfterHeader: String($0)] }
    guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: headers) else {
      throw URLError(.badServerResponse)
    }
    return (try body.data(), response)
  }

  /// Wait for the bot's hello, at most `connectSeconds`; a socket that is not running fails at once,
  /// but one the app stopped waits too: the screens' first reads on coming back to the front can
  /// run before the app's `start`, and failing them showed every card as not updated.
  private func ready() async throws {
    if isOpen { return }
    guard runner != nil || away else { throw URLError(.notConnectedToInternet) }
    let id = UUID()
    let timeout = Task {
      try await self.sleep(Self.connectSeconds)
      self.expire(id)
    }
    defer { timeout.cancel() }
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
      waiting[id] = continuation
    }
  }

  /// Wait for watch `name`'s document on this socket, at most `connectSeconds`; then the read
  /// goes as a request.
  private func firstDoc(_ name: String) async throws {
    let id = UUID()
    let timeout = Task {
      try await self.sleep(Self.connectSeconds)
      self.awaitingDoc[name]?.removeValue(forKey: id)?.resume()
    }
    defer { timeout.cancel() }
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
      awaitingDoc[name, default: [:]][id] = continuation
    }
  }

  private func expire(_ id: UUID) {
    waiting.removeValue(forKey: id)?.resume(throwing: URLError(.notConnectedToInternet))
  }
}
