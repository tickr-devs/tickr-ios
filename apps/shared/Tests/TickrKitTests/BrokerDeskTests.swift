import Foundation
import Testing
@testable import TickrKit

/// Answers each request from what the test set, after `before` ran (while the request is out).
private final class BrokerRoute: APITransport {
  let status: Int
  let body: Data
  let failure: (any Error)?
  let before: @Sendable () async -> Void

  init(
    _ status: Int = 200, body: Data = Data(), failure: (any Error)? = nil,
    before: @escaping @Sendable () async -> Void = {}
  ) {
    self.status = status
    self.body = body
    self.failure = failure
    self.before = before
  }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    await before()
    if let failure { throw failure }
    let url = try #require(request.url)
    return (body, try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
  }
}

@MainActor
@Suite struct BrokerDeskTests {
  private func client(_ route: BrokerRoute) throws -> APIClient {
    APIClient(baseURL: try #require(URL(string: "http://127.0.0.1:8766")), transport: route)
  }

  /// A desk that has read the keys once.
  private func readDesk() async throws -> BrokerDesk {
    let desk = BrokerDesk()
    await desk.refresh(client: try client(BrokerRoute(body: fixture("broker-v1.json"))))
    #expect(desk.document != nil && desk.error == nil)
    return desk
  }

  @Test func aFailedReadClearsTheKeysAndSaysWhy() async throws {
    let desk = try await readDesk()
    await desk.refresh(client: try client(BrokerRoute(failure: URLError(.timedOut))))
    #expect(desk.document == nil && desk.error != nil)
  }

  @Test func aBotWithoutTheRouteShowsNothing() async throws {
    let desk = try await readDesk()
    let answer = Data(#"{"api_version": 1, "error": "not_found", "cause": "no resource"}"#.utf8)
    await desk.refresh(client: try client(BrokerRoute(404, body: answer)))
    #expect(desk.document == nil && desk.error == nil)
  }

  @Test func aCancelledReadChangesNothing() async throws {
    let desk = try await readDesk()
    await desk.refresh(client: try client(BrokerRoute(failure: CancellationError())))
    #expect(desk.document != nil && desk.error == nil)
  }

  @Test func anAnswerToAReadBeforeTheResetIsDropped() async throws {
    let desk = BrokerDesk()
    await desk.refresh(client: try client(BrokerRoute(body: fixture("broker-v1.json")) { await desk.reset() }))
    #expect(desk.document == nil && desk.error == nil)
    await desk.refresh(client: try client(BrokerRoute(failure: URLError(.timedOut)) { await desk.reset() }))
    #expect(desk.error == nil)
  }
}
