import Foundation
import SwiftUI
import Synchronization
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import UIKit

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

  /// A model that read the stopped-with-a-position fixture, its bot in `state`, silent when `stale`,
  /// its positions' stops in `stop` when given.
  private func model(state: String = "stopped", stale: Bool = true, stop: String? = nil) async throws -> AppModel {
    var object = try fixtureObject("status-response-v1.stopped-left-open.json")
    var status = try #require(object["status"] as? [String: Any])
    status["bot_state"] = state
    if let stop {
      let positions = try #require(status["positions"] as? [[String: Any]])
      status["positions"] = positions.map { position in
        let held = position["stop"] as? [String: Any] ?? [:]
        return position.merging(["stop": held.merging(["state": stop]) { $1 }]) { $1 }
      }
    }
    object["status"] = status
    object["stale"] = stale
    let body = try JSONSerialization.data(withJSONObject: object)
    StatusStub.body.withLock { $0 = body }
    let model = AppModel.pointed(at: Self.address)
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
    #expect(model.unattended?.reason == .stopped && model.alarmsEverywhere)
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

  @Test("A running bot's position without a stop is said on every tab, on the live day over a live link")
  func missingStop() async throws {
    #expect(try await !model(state: "running", stale: false, stop: "verified").alarmsEverywhere)
    let model = try await model(state: "running", stale: false, stop: "missing")
    #expect(model.unattended == nil && model.alarmsEverywhere)
    model.selectedDay = try WireDate("2026-11-13")
    #expect(!model.alarmsEverywhere)
    model.selectedDay = nil
    #expect(model.alarmsEverywhere)
    await loseLink(model)
    #expect(!model.alarmsEverywhere)
  }

  @Test("The bar repeats the alarm on a tab and the link's state everywhere; of both the alarm is seen")
  func barMessage() async throws {
    let model = try await model(state: "running")
    #expect(LinkMessage.Said.of(model, alarms: true) == .alarm)
    #expect(LinkMessage.Said.of(model, alarms: false) == nil, "a pushed form does not repeat it")
    await loseLink(model)
    let link = try #require(model.connectionMessage)
    #expect(LinkMessage.Said.of(model, alarms: true) == .link(link))
    #expect(LinkMessage.Said.of(model, alarms: false) == .link(link))
    #expect(LinkMessage.Said.of(alarm: true, link: link) == .alarm)
    #expect(LinkMessage.Said.of(alarm: false, link: nil) == nil)
  }

  @Test("Every tab but Home repeats the alarm, and of the pushed screens the one that asks to")
  func screensThatRepeatIt() {
    func screen(_ tab: AppTab?) -> Screen<EmptyView, EmptyView, EmptyView> {
      Screen(L10n.Risk.title, tab: tab, actions: { EmptyView() }, content: { EmptyView() })
    }
    #expect(!screen(.home).alarms)
    #expect(screen(.positions).alarms)
    #expect(!screen(nil).alarms)
    #expect(screen(nil).repeatsAlarm().alarms)
  }

  @Test("A recorded day says nothing of the bot's state now")
  func recordedDay() async throws {
    let model = try await model()
    model.selectedDay = try WireDate("2026-11-13")
    #expect(model.unattended == nil)
    #expect(!model.pricesStand)
  }
}

/// The positions of a bot that is down, in their panel on the narrowest iPhone.
@MainActor
@Suite struct StoppedPanelFitTests {
  /// The narrowest iPhone's width less the page's insets on both sides, in points.
  static let room: CGFloat = 375 - 2 * Tokens.Space.l

  struct Holding {
    var symbol = "WXYZW"
    var quantity = "10"
    var stop = "11.90"
  }

  /// The panel over `holdings`, each otherwise like the fixture's position.
  static func panel(_ holdings: [Holding]) throws -> some View {
    var object = try fixtureObject("status-response-v1.stopped-left-open.json")
    var status = try #require(object["status"] as? [String: Any])
    let position = try #require((status["positions"] as? [[String: Any]])?.first)
    let stop = try #require(position["stop"] as? [String: Any])
    status["positions"] = holdings.map { holding in
      position.merging(["symbol": holding.symbol, "quantity": holding.quantity,
        "stop": stop.merging(["price": holding.stop]) { $1 }]) { $1 }
    }
    object["status"] = status
    let stopped = try #require(StoppedPositions.make(unattended: try decode(StatusResponseV1.self, object)))
    return StoppedPositionsPanel(stopped) { EmptyView() }
  }

  private static func height(_ holdings: [Holding], _ text: DynamicTypeSize) throws -> CGFloat {
    UIHostingController(rootView: try panel(holdings).environment(\.dynamicTypeSize, text))
      .sizeThatFits(in: CGSize(width: room, height: .greatestFiniteMagnitude)).height
  }

  // The long value stands in the first row of both panels, so both lay their rows out the same way,
  // and only the second row's lines can differ. A row's identity is its ticker, so no panel repeats one.

  @Test("A five-letter ticker takes one line, as a one-letter one does", arguments: DynamicTypeSize.allCases)
  func ticker(text: DynamicTypeSize) throws {
    let first = Holding(), long = Holding(symbol: "WXYZV"), short = Holding(symbol: "F")
    #expect(try Self.height([first, long], text) == Self.height([first, short], text))
  }

  @Test("A stop above a thousand dollars takes one line, as a short one does", arguments: DynamicTypeSize.allCases)
  func price(text: DynamicTypeSize) throws {
    let first = Holding(quantity: "5", stop: "1234.50")
    let long = Holding(symbol: "WXYZV", quantity: "5", stop: "1234.50")
    let short = Holding(symbol: "WXYZV", quantity: "5", stop: "9.50")
    #expect(try Self.height([first, long], text) == Self.height([first, short], text))
  }
}

/// The positions of a bot that is down, in their panel on the narrowest iPhone.
@MainActor
@Suite struct ProofPanelBefore {
  /// The narrowest iPhone's width less the page's insets on both sides, in points.
  static let room: CGFloat = 375 - 2 * Tokens.Space.l

  struct Holding {
    var symbol = "WXYZW"
    var quantity = "10"
    var stop = "11.90"
  }

  /// The panel over `holdings`, each otherwise like the fixture's position.
  static func panel(_ holdings: [Holding]) throws -> some View {
    var object = try fixtureObject("status-response-v1.stopped-left-open.json")
    var status = try #require(object["status"] as? [String: Any])
    let position = try #require((status["positions"] as? [[String: Any]])?.first)
    let stop = try #require(position["stop"] as? [String: Any])
    status["positions"] = holdings.map { holding in
      position.merging(["symbol": holding.symbol, "quantity": holding.quantity,
        "stop": stop.merging(["price": holding.stop]) { $1 }]) { $1 }
    }
    object["status"] = status
    let stopped = try #require(StoppedPositions.make(unattended: try decode(StatusResponseV1.self, object)))
    return PanelBefore(stopped) { EmptyView() }
  }

  private static func height(_ holdings: [Holding], _ text: DynamicTypeSize) throws -> CGFloat {
    UIHostingController(rootView: try panel(holdings).environment(\.dynamicTypeSize, text))
      .sizeThatFits(in: CGSize(width: room, height: .greatestFiniteMagnitude)).height
  }

  // The long value stands in the first row of both panels, so both lay their rows out the same way,
  // and only the second row's lines can differ. A row's identity is its ticker, so no panel repeats one.

  @Test("A five-letter ticker takes one line, as a one-letter one does", arguments: DynamicTypeSize.allCases)
  func ticker(text: DynamicTypeSize) throws {
    let first = Holding(), long = Holding(symbol: "WXYZV"), short = Holding(symbol: "F")
    #expect(try Self.height([first, long], text) == Self.height([first, short], text))
  }

  @Test("A stop above a thousand dollars takes one line, as a short one does", arguments: DynamicTypeSize.allCases)
  func price(text: DynamicTypeSize) throws {
    let first = Holding(quantity: "5", stop: "1234.50")
    let long = Holding(symbol: "WXYZV", quantity: "5", stop: "1234.50")
    let short = Holding(symbol: "WXYZV", quantity: "5", stop: "9.50")
    #expect(try Self.height([first, long], text) == Self.height([first, short], text))
  }
}

/// The positions of a bot that is down, in their panel on the narrowest iPhone.
@MainActor
@Suite struct ProofPanelNoPriceFix {
  /// The narrowest iPhone's width less the page's insets on both sides, in points.
  static let room: CGFloat = 375 - 2 * Tokens.Space.l

  struct Holding {
    var symbol = "WXYZW"
    var quantity = "10"
    var stop = "11.90"
  }

  /// The panel over `holdings`, each otherwise like the fixture's position.
  static func panel(_ holdings: [Holding]) throws -> some View {
    var object = try fixtureObject("status-response-v1.stopped-left-open.json")
    var status = try #require(object["status"] as? [String: Any])
    let position = try #require((status["positions"] as? [[String: Any]])?.first)
    let stop = try #require(position["stop"] as? [String: Any])
    status["positions"] = holdings.map { holding in
      position.merging(["symbol": holding.symbol, "quantity": holding.quantity,
        "stop": stop.merging(["price": holding.stop]) { $1 }]) { $1 }
    }
    object["status"] = status
    let stopped = try #require(StoppedPositions.make(unattended: try decode(StatusResponseV1.self, object)))
    return PanelNoPriceFix(stopped) { EmptyView() }
  }

  private static func height(_ holdings: [Holding], _ text: DynamicTypeSize) throws -> CGFloat {
    UIHostingController(rootView: try panel(holdings).environment(\.dynamicTypeSize, text))
      .sizeThatFits(in: CGSize(width: room, height: .greatestFiniteMagnitude)).height
  }

  // The long value stands in the first row of both panels, so both lay their rows out the same way,
  // and only the second row's lines can differ. A row's identity is its ticker, so no panel repeats one.

  @Test("A five-letter ticker takes one line, as a one-letter one does", arguments: DynamicTypeSize.allCases)
  func ticker(text: DynamicTypeSize) throws {
    let first = Holding(), long = Holding(symbol: "WXYZV"), short = Holding(symbol: "F")
    #expect(try Self.height([first, long], text) == Self.height([first, short], text))
  }

  @Test("A stop above a thousand dollars takes one line, as a short one does", arguments: DynamicTypeSize.allCases)
  func price(text: DynamicTypeSize) throws {
    let first = Holding(quantity: "5", stop: "1234.50")
    let long = Holding(symbol: "WXYZV", quantity: "5", stop: "1234.50")
    let short = Holding(symbol: "WXYZV", quantity: "5", stop: "9.50")
    #expect(try Self.height([first, long], text) == Self.height([first, short], text))
  }
}
