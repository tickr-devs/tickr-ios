import FactoryTesting
import Foundation
import Synchronization
import Testing
@testable import Tickr
import TickrKit

/// Answers GET /status with the document the test sets, or not at all; every other route is one
/// an older bot does not have.
struct StatusStub: APITransport {
  /// The document of the next answers; nil when the bot can't be reached.
  static let body = Mutex<Data?>(nil)
  static let okStatus = 200
  static let notFound = 404
  static let route = "/status"

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    guard let body = Self.body.withLock({ $0 }) else { throw URLError(.cannotConnectToHost) }
    let url = try #require(request.url)
    let served = url.path().hasSuffix(Self.route)
    let response = try #require(HTTPURLResponse(url: url, statusCode: served ? Self.okStatus : Self.notFound,
      httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]))
    return (served ? body : Data(), response)
  }
}

/// What the iPhone's screens say of a bot that is down with a position open: the headline, the pill
/// of the other tabs, Home's panel and the chart's "Live".
@MainActor
@Suite(.container, .serialized) struct BotDownModelTests {
  static let address = URL(string: "http://status.test")!

  init() {
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: StatusStub())
    }
  }

  /// A model that read the stopped-with-a-position fixture, its bot in `state`.
  private func model(state: String = "stopped") async throws -> AppModel {
    var object = try fixtureObject("status-response-v1.stopped-left-open.json")
    var status = try #require(object["status"] as? [String: Any])
    status["bot_state"] = state
    object["status"] = status
    object["stale"] = true
    let body = try JSONSerialization.data(withJSONObject: object)
    StatusStub.body.withLock { $0 = body }
    let model = AppModel()
    model.connection = Connection(address: Self.address)
    await model.refresh()
    #expect(model.response != nil && model.readFailure == nil)
    return model
  }

  /// The bot can't be reached any more: enough failed reads in a row that the app says so.
  private func loseLink(_ model: AppModel) async {
    StatusStub.body.withLock { $0 = nil }
    for _ in 0..<ReadFailures.shownAfter { await model.refresh() }
    #expect(model.readFailure != nil)
  }

  @Test("Stopped with a position: the headline, the other tabs' pill, the panel and the chart all follow it")
  func stopped() async throws {
    let model = try await model()
    #expect(model.headline.botDown && model.headline.severity == .attention)
    #expect(model.unattended?.reason == .stopped)
    #expect(model.stoppedPositions?.reason == .stopped)
    #expect(model.pricesStand)
  }

  @Test("While the link is down it speaks first, and only a stop the bot reported keeps its panel",
    arguments: [("stopped", true), ("running", false)])
  func linkDown(state: String, panel: Bool) async throws {
    let model = try await model(state: state)
    #expect(model.unattended != nil && model.stoppedPositions != nil)
    await loseLink(model)
    #expect(!model.headline.botDown)
    #expect(model.headline == Headline.make(response: model.response, readFailed: true))
    #expect(model.unattended == nil)
    #expect((model.stoppedPositions != nil) == panel)
  }

  @Test("A recorded day says nothing of the bot's state now")
  func recordedDay() async throws {
    let model = try await model()
    model.selectedDay = try WireDate("2026-11-13")
    #expect(model.unattended == nil)
    #expect(!model.pricesStand)
  }
}
