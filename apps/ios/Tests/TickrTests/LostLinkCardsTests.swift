import Foundation
import Synchronization
import Testing
@testable import Tickr
import TickrKit

/// Answers a route with its fixture, refuses it, or has no link at all.
private struct CardsStub: APITransport {
  enum Link: Sendable { case answers, refuses, down }
  static let link = Mutex(Link.answers)
  static let okStatus = 200
  static let notFound = 404
  /// The fixture of each route a card is read from.
  static let files = ["/account": "account-response-v1.json", "/symbols": "symbols-v1.json",
    "/skipped": "skipped-v1.json", "/watching": "watching-v1.json", "/lab/replay": "lab-replay-v1.json"]

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let link = Self.link.withLock { $0 }
    if link == .down { throw URLError(.cannotConnectToHost) }
    let url = try #require(request.url)
    let file = link == .answers ? Self.files[url.path()] : nil
    let body = try file.map { try Data(contentsOf: fixturesDir.appending(path: $0)) }
    let response = try #require(HTTPURLResponse(url: url, statusCode: body == nil ? Self.notFound : Self.okStatus,
      httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"]))
    return (body ?? Data(), response)
  }
}

/// While the link to the bot is down the iPhone's cards keep their last data, which the screen dims; a
/// refusal of the bot clears them, so an old answer never reads as current.
@MainActor
@Suite(.container, .serialized) struct LostLinkCardsTests {
  static let address = URL(string: "http://cards.test")!

  init() {
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: CardsStub())
    }
  }

  @Test("Without a link the cards keep what they show; a refusal clears them")
  func keepsCards() async {
    let model = AppModel()
    model.connection = Connection(address: Self.address)
    let lab = LabModel()
    func read(_ link: CardsStub.Link) async -> [Bool] {
      CardsStub.link.withLock { $0 = link }
      await model.refreshAccount()
      await model.refreshFlow()
      await lab.refreshReplay(Self.address)
      return [model.account != nil, model.symbols != nil, model.skipped != nil, model.watching != nil, lab.replay != nil]
    }
    #expect(await read(.answers).allSatisfy { $0 })
    #expect(await read(.down).allSatisfy { $0 })
    #expect(model.accountError == nil && model.symbolsError == nil && lab.replayFailure == nil)
    #expect(await !read(.refuses).contains(true))
  }
}
