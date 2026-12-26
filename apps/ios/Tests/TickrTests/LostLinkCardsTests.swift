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
    "/skipped": "skipped-v1.json", "/watching": "watching-v1.json", "/flow": "flow-v1.json", "/movers": "movers-v1.json",
    "/lab/replay": "lab-replay-v1.json"]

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
  static let daySeconds: TimeInterval = 86_400

  init() {
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: CardsStub())
    }
  }

  /// The longest a test waits for the turn of the day, and how often it looks.
  static let turnWait = Duration.seconds(20)
  static let turnPoll = Duration.milliseconds(50)

  @Test("Midnight without a link takes the day before off the cards, with no read to say so")
  func midnightWithoutLink() async throws {
    let clock = MovingClock(try WireTime("2026-11-17T04:59:59.000Z").date)
    Container.shared.now.register { { clock.now } }
    let model = AppModel()
    model.connection = Connection(address: Self.address)
    CardsStub.link.withLock { $0 = .answers }
    await model.refreshFlow()
    CardsStub.link.withLock { $0 = .down }
    let turn = model.followDayTurn()
    defer { turn.cancel() }
    await Task.yield()
    #expect(model.symbols != nil && model.watching != nil)
    clock.advance(MovingClock.step)
    let waiting = ContinuousClock()
    let deadline = waiting.now.advanced(by: Self.turnWait)
    while model.symbols != nil, waiting.now < deadline { try await Task.sleep(for: Self.turnPoll) }
    #expect(model.symbols == nil && model.flow == nil && model.watching == nil && model.movers == nil && model.skipped == nil)
  }

  @Test("Without a link the cards keep what they show, but never under another day; a refusal clears them")
  func keepsCards() async throws {
    // The day of the fixtures.
    let clock = MovingClock(try WireTime("2026-11-16T15:00:00.000Z").date)
    Container.shared.now.register { { clock.now } }
    let model = AppModel()
    model.connection = Connection(address: Self.address)
    let lab = LabModel()
    func read(_ link: CardsStub.Link) async -> [Bool] {
      CardsStub.link.withLock { $0 = link }
      await model.refreshAccount()
      await model.refreshFlow()
      await lab.refreshReplay(Self.address)
      return [model.account != nil, lab.replay != nil, model.symbols != nil, model.skipped != nil, model.watching != nil]
    }
    func stripCards() -> [Bool] { [model.flow != nil, model.movers != nil] }
    #expect(await read(.answers).allSatisfy { $0 })
    #expect(await read(.down).allSatisfy { $0 })
    #expect(stripCards().allSatisfy { $0 })
    #expect(model.accountError == nil && model.symbolsError == nil && lab.replayFailure == nil)
    // The clock passes midnight while the link is down: the day before goes, the account stays.
    clock.advance(Self.daySeconds)
    #expect(await read(.down) == [true, true, false, false, false])
    #expect(!stripCards().contains(true))
    clock.advance(-Self.daySeconds)
    #expect(await read(.answers).allSatisfy { $0 })
    #expect(await !read(.refuses).contains(true))
    // The cards with a strip keep this day's reads and say so on it.
    #expect(stripCards().allSatisfy { $0 } && model.flowStale != nil && model.moversStale != nil)
  }
}
