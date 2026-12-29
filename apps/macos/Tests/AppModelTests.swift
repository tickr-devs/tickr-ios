import CoreGraphics
import FactoryTesting
import Foundation
import Synchronization
import Testing
@testable import TickrDesign
import TickrKit
@testable import TickrScreens

/// A live socket's dialer that records each upgrade and answers none: every socket ends at once,
/// as a lost link.
final class CountingDialer: LiveDialer, Sendable {
  private let requests = Mutex<[URLRequest]>([])

  var opened: [URLRequest] { requests.withLock { $0 } }

  func open(_ request: URLRequest) -> any LiveWire {
    requests.withLock { $0.append(request) }
    return LostWire()
  }
}

/// A device clock a test moves on by hand.
final class MovingClock: Sendable {
  /// A step the bot's clock takes notice of, inside the window its stamps count in, in seconds.
  static let step = BotClock.windowSeconds / 2

  private let time: Mutex<Date>

  init(_ start: Date) { time = Mutex(start) }

  var now: Date { time.withLock { $0 } }

  func advance(_ seconds: TimeInterval) { time.withLock { $0 += seconds } }
}

/// A wire whose link is already lost.
struct LostWire: LiveWire {
  func send(_ text: String) async throws { throw LiveEnd.lost }
  func receive() async throws -> String { throw LiveEnd.lost }
  func close() {}
}

/// Answers the API reads the app model makes from canned bodies by path, and records the
/// symbols whose bars were asked for. Shared state, so the suite runs one test at a time.
final class RouteProtocol: URLProtocol {
  struct Routes: Sendable {
    var bodies: [String: Data] = [:]
    /// Symbols whose today was asked of market data (GET /chart).
    var chartSymbols: [String] = []
    var idempotencyKeys: [String?] = []
    /// Every path asked for, in the order asked.
    var paths: [String] = []
    /// Paths whose request gets no answer: the connection drops.
    var failing: Set<String> = []
    /// How those requests, and all of them while the link is `down`, fail.
    var lostAs = URLError.Code.networkConnectionLost
    /// Nothing gets an answer: the link is down.
    var down = false
    /// The link goes down as the next command is sent.
    var downAfterSend = false
    /// Bodies of one host only, by host then path; checked before `bodies`.
    var byHost: [String: [String: Data]] = [:]
    /// Paths answered with this HTTP status instead of the usual one (an error body in `bodies`).
    var statuses: [String: Int] = [:]
    /// Older chart pages (GET /chart with `before`), by the date asked; a date without one
    /// answers 404.
    var olderCharts: [String: Data] = [:]
    /// The `before` dates of the chart reads, in the order asked.
    var befores: [String] = []
  }

  static let routes = Mutex(Routes())

  static func session() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [RouteProtocol.self]
    return URLSession(configuration: configuration)
  }

  override static func canInit(with request: URLRequest) -> Bool { true }
  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url else {
      client?.urlProtocol(self, didFailWithError: URLError(.badURL))
      return
    }
    let path = url.path()
    Self.routes.withLock { $0.paths.append(path) }
    if request.httpMethod == "POST" {
      let key = request.value(forHTTPHeaderField: "Idempotency-Key")
      Self.routes.withLock {
        $0.idempotencyKeys.append(key)
        $0.down = $0.down || $0.downAfterSend
      }
    }
    let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
    if let symbol = query.first(where: { $0.name == "symbol" })?.value {
      if path == "/chart" { Self.routes.withLock { $0.chartSymbols.append(symbol) } }
    }
    let before = path == "/chart" ? query.first(where: { $0.name == "before" })?.value : nil
    if let before { Self.routes.withLock { $0.befores.append(before) } }
    let host = url.host()
    let (failing, hostBody) = Self.routes.withLock { routes in
      (routes.down || routes.failing.contains(path), host.flatMap { routes.byHost[$0]?[path] })
    }
    if failing {
      client?.urlProtocol(self, didFailWithError: URLError(Self.routes.withLock { $0.lostAs }))
      return
    }
    let (body, status) = Self.routes.withLock { routes in
      before.map { (routes.olderCharts[$0], nil) } ?? (hostBody ?? routes.bodies[path], routes.statuses[path])
    }
    // A queued command answers 202 Accepted, a read 200 OK (docs/api.md).
    let success = request.httpMethod == "POST" ? 202 : 200
    let response = HTTPURLResponse(url: url, statusCode: status ?? (body == nil ? 404 : success), httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"])
    if let response {
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    }
    client?.urlProtocol(self, didLoad: body ?? Data())
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}

/// Holds a test server's answers back until the test lets them go: a slow server by the test's word,
/// not by a clock that a busy machine outruns. A held answer waits also after its read was cancelled,
/// as a real server's would.
final class AnswerGate: Sendable {
  private struct State {
    var held: Bool
    var waiting: [CheckedContinuation<Void, Never>] = []
  }

  private let state: Mutex<State>

  init(held: Bool = true) { state = Mutex(State(held: held)) }

  /// An answer goes out here: at once, or when `release()` lets it go.
  func pass() async {
    await withCheckedContinuation { answer in
      let waits = state.withLock { state in
        if state.held { state.waiting.append(answer) }
        return state.held
      }
      if !waits { answer.resume() }
    }
  }

  /// How long `reached()` waits for a read that never comes: it only bounds a failure, so it is far
  /// longer than any machine needs for one that does.
  static let patience: Duration = .seconds(60)

  /// Returns once a read waits here; a read that never comes fails the test by name.
  func reached(sourceLocation: SourceLocation = #_sourceLocation) async {
    let deadline = ContinuousClock.now.advanced(by: Self.patience)
    while state.withLock({ $0.waiting.isEmpty }) {
      guard ContinuousClock.now < deadline else {
        Issue.record("no read reached the gate", sourceLocation: sourceLocation)
        return
      }
      await Task.yield()
    }
  }

  /// Answers wait from now on.
  func hold() { state.withLock { $0.held = true } }

  /// The held answers go out, and later ones at once.
  func release() {
    let waiting = state.withLock { state in
      defer { state.waiting = [] }
      state.held = false
      return state.waiting
    }
    for answer in waiting { answer.resume() }
  }
}

/// Answers through `session`, every answer of `host` once `gate` lets it go: a slow server.
struct SlowHost: APITransport {
  let host: String
  let gate: AnswerGate
  let session: URLSession

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    if request.url?.host() == host { await gate.pass() }
    return try await session.data(for: request)
  }
}

/// Answers through `session`, every read of an older chart page (GET /chart with `before`) once
/// `gate` lets it go: a slow page while the chart goes on.
struct SlowOlderPages: APITransport {
  let gate: AnswerGate
  let session: URLSession

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let older = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }?.queryItems?
      .contains { $0.name == "before" } ?? false
    if older { await gate.pass() }
    return try await session.data(for: request)
  }
}

@MainActor
@Suite("App model", .container, .serialized)
struct AppModelTests {
  /// The status fixture with a second open position (EFGH) next to ABCD.
  static func twoPositionStatus() throws -> Data {
    let data = try Data(contentsOf: fixturesDir.appendingPathComponent("status-response-v1.json"))
    var response = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(response["status"] as? [String: Any])
    var positions = try #require(status["positions"] as? [[String: Any]])
    var second = try #require(positions.first)
    second["symbol"] = "EFGH"
    positions.append(second)
    status["positions"] = positions
    response["status"] = status
    return try JSONSerialization.data(withJSONObject: response)
  }

  /// Today's one-minute market data of the status's day (the chart fixture, as 1m candles).
  static func todayChart() throws -> Data {
    let data = try Data(contentsOf: fixturesDir.appendingPathComponent("chart-v1.json"))
    var chart = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    chart["interval"] = "1m"
    return try JSONSerialization.data(withJSONObject: chart)
  }

  /// Another bot's address: nothing is asked of it.
  static let elsewhere = URL(string: "http://127.0.0.1:1") ?? APIClient.defaultBaseURL

  /// The status fixture with the bot in `state`; with `answering`, the outcome of that command.
  static func status(
    botState state: String, stale: Bool = false, answering id: String? = nil, outcome: CommandOutcome = .done,
    edit: (inout [String: Any]) -> Void = { _ in }
  ) throws -> Data {
    let data = try Data(contentsOf: fixturesDir.appendingPathComponent("status-response-v1.json"))
    var response = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
    var status = try #require(response["status"] as? [String: Any])
    status["bot_state"] = state
    if let id {
      status["recent_commands"] = [["command_id": id, "kind": "entry-stop-on", "requested_at": "2026-11-16T15:00:01.000Z",
        "processed_at": "2026-11-16T15:00:02.000Z", "outcome": outcome.rawValue, "cause": NSNull(),
        "cause_codes": [Any]()] as [String: Any]]
    }
    edit(&status)
    response["status"] = status
    response["stale"] = stale
    return try JSONSerialization.data(withJSONObject: response)
  }

  init() throws {
    let file = { (name: String) in try Data(contentsOf: fixturesDir.appendingPathComponent(name)) }
    let bodies = [
      "/status": try Self.twoPositionStatus(),
      "/settings": try file("settings-v1.json"),
      "/bars": try file("bars-v1.json"),
      "/chart": try Self.todayChart(),
    ]
    RouteProtocol.routes.withLock { $0 = RouteProtocol.Routes(bodies: bodies) }
    Container.shared.urlSession.register { RouteProtocol.session() }
  }

  @Test("Every open position gets a row and its own bars, today's from market data as on the Chart")
  func everyPositionCounts() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    await model.refreshPositionBars()
    #expect(model.positions.map(\.id) == ["ABCD", "EFGH"])
    #expect(Set(RouteProtocol.routes.withLock { $0.chartSymbols }) == ["ABCD", "EFGH"])
    // One source of truth: the Overview's card reads today where the Chart does (`DayBars`).
    guard case .marketData(let chart) = model.positionBars("ABCD") else {
      Issue.record("the position card did not read market data")
      return
    }
    #expect(chart.range == .oneDay)
    #expect(model.positions.first?.latestClose == chart.bars.last?.close.value)
  }

  @Test("A status listing positions whose bars were not read reads them at once, not at the next bars poll")
  func positionBarsWithTheirStatus() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    // At launch the bars poll runs before any status: it knows no position and reads nothing.
    await model.refreshPositionBars()
    #expect(RouteProtocol.routes.withLock { $0.chartSymbols }.isEmpty)
    await model.refreshStatus()
    #expect(Set(RouteProtocol.routes.withLock { $0.chartSymbols }) == ["ABCD", "EFGH"])
    #expect(model.positionBars("ABCD") != nil, "the position card has its price rows with the first status")
    // The same positions again: the bars poll keeps them current, the status read does not repeat it.
    let reads = RouteProtocol.routes.withLock { $0.chartSymbols.count }
    await model.refreshStatus()
    #expect(RouteProtocol.routes.withLock { $0.chartSymbols.count } == reads)
  }

  @Test("Today without a current price for every open position waits, never the closed trades alone")
  func todayTotalWithoutPrices() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(model.todayTotal == nil)
    await model.refreshStatus()
    // No bars and no quotes read: neither row has a price, so no partial sum.
    #expect(model.positions.allSatisfy { $0.unrealized == nil })
    #expect(model.todayTotal == nil)
    #expect(model.shownDayTotal == nil && model.shownDayParts == nil)
  }

  @Test("The daily room is the bot's own number, never computed by the app")
  func dailyRoomComesFromStatus() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(model.dailyRoom == nil)
    await model.refreshStatus()
    #expect(model.dailyRoom == Decimal(string: "248.40"))
  }

  @Test("A failed account read clears the earlier answer")
  func accountFailureClears() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    RouteProtocol.routes.withLock { $0.bodies["/account"] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("account-response-v1.json")) }
    await model.refreshAccount()
    #expect(model.account?.account.matchesRecords == true)
    RouteProtocol.routes.withLock { $0.bodies["/account"] = nil }
    await model.refreshAccount()
    #expect(model.account == nil)
    #expect(model.accountError != nil)
  }

  /// The fixture of each route a card of the shown day is read from.
  static let dayFiles = ["/symbols": "symbols-v1.json", "/skipped": "skipped-v1.json",
    "/performance": "performance-v1.json", "/events": "day-events-v1.json", "/flow": "flow-v1.json",
    "/watching": "watching-v1.json", "/movers": "movers-v1.json"]

  @Test("Without a link the cards keep what they show, but never under another day; a refusal clears them")
  func lostLinkKeepsCards() async throws {
    let clock = MovingClock(try WireTime("2026-11-16T15:00:00.000Z").date)
    Container.shared.now.register { { clock.now } }
    let files = Self.dayFiles.merging(
      ["/account": "account-response-v1.json", "/lab/replay": "lab-replay-v1.json"]) { day, _ in day }
    try RouteProtocol.routes.withLock { routes in
      for (path, name) in files { routes.bodies[path] = try Data(contentsOf: fixturesDir.appendingPathComponent(name)) }
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    func readAll() async {
      await model.refreshAccount()
      await model.refreshFlow()
      await model.refreshSkipped()
      await model.refreshPerformance()
      await model.refreshLabReplay()
    }
    func ofTheDay() -> [Bool] {
      [model.symbols != nil, model.skipped != nil, model.performance != nil, model.events != nil, model.flow != nil,
        model.watching != nil, model.movers != nil]
    }
    func shown() -> [Bool] { ofTheDay() + [model.account != nil, model.labReplay != nil] }
    await readAll()
    #expect(shown().allSatisfy { $0 })
    RouteProtocol.routes.withLock { $0.down = true }
    await readAll()
    #expect(shown().allSatisfy { $0 })
    // The clock passes midnight while the link is down: the day before goes.
    clock.advance(Self.daySeconds)
    await readAll()
    #expect(!ofTheDay().contains(true))
    clock.advance(-Self.daySeconds)
    RouteProtocol.routes.withLock { $0.down = false }
    await readAll()
    #expect(shown().allSatisfy { $0 })
    #expect(model.accountError == nil && model.symbolsError == nil && model.performanceError == nil)
    RouteProtocol.routes.withLock { routes in
      for path in files.keys { routes.bodies[path] = nil }
    }
    await readAll()
    // The cards with a strip keep this day's reads and say so on it.
    #expect([model.account == nil, model.labReplay == nil, model.symbols == nil, model.skipped == nil,
      model.performance == nil, model.events == nil].allSatisfy { $0 })
    #expect(model.flowStale != nil && model.watchingStale != nil && model.moversStale != nil)
  }

  /// The longest a test waits for the turn of the day, and how often it looks.
  static let turnWait = Duration.seconds(20)
  static let turnPoll = Duration.milliseconds(50)

  @Test("Midnight without a link takes the day before off the cards, with no read to say so")
  func midnightWithoutLink() async throws {
    let clock = MovingClock(try WireTime("2026-11-17T04:59:59.000Z").date)
    Container.shared.now.register { { clock.now } }
    try RouteProtocol.routes.withLock { routes in
      for (path, name) in Self.dayFiles {
        routes.bodies[path] = try Data(contentsOf: fixturesDir.appendingPathComponent(name))
      }
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshFlow()
    await model.refreshSkipped()
    await model.refreshPerformance()
    RouteProtocol.routes.withLock { $0.down = true }
    let turn = model.followDayTurn()
    defer { turn.cancel() }
    await Task.yield()
    #expect(model.symbols != nil && model.events != nil && model.performance != nil)
    clock.advance(MovingClock.step)
    let waiting = ContinuousClock()
    let deadline = waiting.now.advanced(by: Self.turnWait)
    while model.symbols != nil, waiting.now < deadline { try await Task.sleep(for: Self.turnPoll) }
    #expect(model.symbols == nil && model.flow == nil && model.watching == nil && model.movers == nil)
    #expect(model.skipped == nil && model.events == nil && model.performance == nil)
  }

  @Test("At another address without a link nothing of the bot before stays, its journal neither")
  func otherAddressForgetsCards() async throws {
    let noon = try WireTime("2026-11-16T15:00:00.000Z").date
    Container.shared.now.register { { noon } }
    try RouteProtocol.routes.withLock { routes in
      for (path, name) in Self.dayFiles {
        routes.bodies[path] = try Data(contentsOf: fixturesDir.appendingPathComponent(name))
      }
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshFlow()
    #expect(model.events != nil)
    RouteProtocol.routes.withLock { $0.down = true }
    model.connect(to: try #require(URL(string: "http://localhost:8766")))
    await model.refreshFlow()
    #expect(model.events == nil && model.symbols == nil && model.flow == nil)
  }

  @Test("A read that failed at the address before is no failure at the new one, which is still being read")
  func otherAddressForgetsFailures() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    RouteProtocol.routes.withLock { $0.down = true }
    model.selectedDay = try WireDate("2026-11-13")
    await model.readSelectedDayDocument()
    await model.refreshSettings()
    await model.refreshAccount()
    await model.refreshFlow()
    await model.refreshSkipped()
    await model.refreshPerformance()
    #expect(model.settingsError != nil && model.accountError != nil && model.symbolsError != nil)
    #expect(model.skippedError != nil && model.performanceError != nil && model.dayError != nil)
    model.connect(to: try #require(URL(string: "http://localhost:8766")))
    #expect(model.settingsError == nil && model.accountError == nil && model.symbolsError == nil)
    #expect(model.skippedError == nil && model.performanceError == nil && model.dayError == nil)
  }

  @Test("A failed broker-account read clears the list and says why; a bot without the route says nothing")
  func brokerAccountsFailure() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    let path = Self.brokerAccountsPath
    RouteProtocol.routes.withLock { $0.bodies[path] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("broker-accounts-v1.json")) }
    await model.refreshBrokerAccounts()
    #expect(model.brokerAccounts != nil && model.brokerAccountsError == nil)
    RouteProtocol.routes.withLock {
      $0.bodies[path] = try? Data(contentsOf: fixturesDir.appendingPathComponent("error-v1.json"))
      $0.statuses[path] = Self.forbidden
    }
    await model.refreshBrokerAccounts()
    #expect(model.brokerAccounts == nil, "a failed read never shows the older list as current")
    #expect(model.brokerAccountsError != nil && model.showsBroker, "the card says the read failed")
    var notFound = try #require(try JSONSerialization.jsonObject(with:
      Data(contentsOf: fixturesDir.appendingPathComponent("error-v1.json"))) as? [String: Any])
    notFound["error"] = "not_found"
    let refusal = try JSONSerialization.data(withJSONObject: notFound)
    RouteProtocol.routes.withLock {
      $0.bodies[path] = refusal
      $0.statuses[path] = Self.notFound
    }
    await model.refreshBrokerAccounts()
    #expect(model.brokerAccounts == nil && !model.showsBroker, "an older bot has no card and no row at all")
  }

  /// The broker-account read's path (docs/api.md) and the HTTP statuses of its refusals.
  static let brokerAccountsPath = "/broker-accounts"
  static let forbidden = 403
  static let notFound = 404

  @Test("A late broker-account list from the server before a switch never shows as the new server's")
  func lateBrokerAccountsAreDropped() async throws {
    let list = try Data(contentsOf: fixturesDir.appendingPathComponent("broker-accounts-v1.json"))
    RouteProtocol.routes.withLock { $0.byHost[Self.slowHost] = [Self.brokerAccountsPath: list] }
    let gate = AnswerGate()
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token,
        transport: SlowHost(host: Self.slowHost, gate: gate, session: RouteProtocol.session()))
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    let late = Task { await model.refreshBrokerAccounts() }
    await gate.reached()
    model.connect(to: try #require(URL(string: "http://localhost:8766")))
    gate.release()
    await late.value
    #expect(model.brokerAccounts == nil, "the old server's list replaced the new one's")
  }

  @Test("The broker account's hold card waits for the bot once its choice is queued; another account's stays ready")
  func chooseAccountPhase() async throws {
    RouteProtocol.routes.withLock { $0.bodies["/commands/choose-account"] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("command-accepted-v1.json")) }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    let chosen = OperatorCommand.chooseAccount("handle-a")
    #expect(model.phase(of: chosen) == .ready)
    await model.send(chosen, title: "Choose")
    #expect(Self.sentCount() == 1)
    #expect(model.phase(of: chosen) == .loading)
    #expect(model.phase(of: .chooseAccount("handle-b")) == .ready)
  }

  @Test("Today and ages follow the bot's clock (served_at), not this Mac's")
  func botClock() async throws {
    // The Mac says Sunday Nov 15; the bot (the fixture) serves Monday Nov 16, 10:00:02 New York.
    let mac = try WireTime("2026-11-15T17:00:00.000Z").date
    Container.shared.now.register { { mac } }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(model.today == (try WireDate("2026-11-15")))
    await model.refreshStatus()
    #expect(model.today == (try WireDate("2026-11-16")))
    let served = try WireTime("2026-11-16T15:00:02.123Z").date
    #expect(abs(model.botNow.timeIntervalSince(served)) < 1)
    #expect(model.isLive)
  }

  @Test("While the tour runs the bot's clock stands with the moment it serves")
  func tourHoldsTheBotClock() async throws {
    let clock = MovingClock(try WireTime("2026-11-16T15:00:00.000Z").date)
    Container.shared.now.register { { clock.now } }
    let tour = Tour(enabled: false)
    Container.shared.tour.register { tour }
    tour.replay()
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    let held = model.botNow
    clock.advance(MovingClock.step)
    await model.refreshStatus()
    #expect(abs(model.botNow.timeIntervalSince(held)) < 1)
  }

  @Test("The session strip's stripes drift only while the bot runs with live, fresh status")
  func sessionStripesGate() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    // No status yet: still.
    #expect(!JobsSection.stripesMove(reduceMotion: false, model: model))
    RouteProtocol.routes.withLock { $0.bodies["/status"] = try? Self.status(botState: "running") }
    await model.refreshStatus()
    #expect(JobsSection.stripesMove(reduceMotion: false, model: model))
    #expect(!JobsSection.stripesMove(reduceMotion: true, model: model))
    RouteProtocol.routes.withLock { $0.bodies["/status"] = try? Self.status(botState: "running", stale: true) }
    await model.refreshStatus()
    #expect(!JobsSection.stripesMove(reduceMotion: false, model: model))
    RouteProtocol.routes.withLock { $0.bodies["/status"] = try? Self.status(botState: "stopped") }
    await model.refreshStatus()
    #expect(!JobsSection.stripesMove(reduceMotion: false, model: model))
  }

  /// A failed read keeps what this day's reads showed, dated by the card's strip (board CardStale),
  /// and Retry clears the strip once the read answers.
  @Test("The shown day's flow and watched symbols are read; a failed read keeps each, dated")
  func flowAndWatching() async throws {
    let noon = try WireTime("2026-11-16T15:00:00.000Z").date
    Container.shared.now.register { { noon } }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    let flow = try Data(contentsOf: fixturesDir.appendingPathComponent("flow-v1.json"))
    RouteProtocol.routes.withLock {
      $0.bodies["/flow"] = flow
      $0.bodies["/watching"] = try? Data(contentsOf: fixturesDir.appendingPathComponent("watching-v1.json"))
    }
    await model.refreshFlow()
    #expect(model.flow?.stages.count == FlowStage.allCases.count)
    #expect(model.watching?.rows.first?.symbol == "ABCD")
    #expect(model.flowStale == nil)
    RouteProtocol.routes.withLock { $0.bodies["/flow"] = nil }
    await model.refreshFlow()
    #expect(model.flow?.stages.count == FlowStage.allCases.count)
    let stale = try #require(model.flowStale)
    #expect(stale.shownAt != nil)
    #expect(String(localized: stale.title) == "The bot could not build the funnel")
    #expect(model.watching != nil)
    #expect(model.watchingStale == nil)
    RouteProtocol.routes.withLock { $0.bodies["/flow"] = flow }
    #expect(await model.retry(.funnel))
    #expect(model.flowStale == nil)
  }

  @Test("Performance over the days ending on the shown day is read; a failed read clears it")
  func performance() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    RouteProtocol.routes.withLock { $0.bodies["/performance"] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("performance-v1.json")) }
    await model.refreshPerformance()
    #expect(model.performance?.trades == 5)
    #expect(model.performance?.exclusions.count == 1)
    RouteProtocol.routes.withLock { $0.bodies["/performance"] = nil }
    await model.refreshPerformance()
    #expect(model.performance == nil)
    #expect(model.performanceError != nil)
  }

  @Test("The shown day's skipped signals are read; a failed read clears them")
  func skippedSignals() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    RouteProtocol.routes.withLock { $0.bodies["/skipped"] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("skipped-v1.json")) }
    await model.refreshSkipped()
    #expect(model.skipped?.signals.map(\.admission) == [.refused, .refused, .notEvaluated])
    RouteProtocol.routes.withLock { $0.bodies["/skipped"] = nil }
    await model.refreshSkipped()
    #expect(model.skipped == nil)
    #expect(model.skippedError != nil)
  }

  @Test("The chart reads a symbol's decisions; a failed read clears them")
  func chartDecisions() async throws {
    let chart = ChartModel()
    let day = try WireDate("2026-11-16")
    RouteProtocol.routes.withLock { $0.bodies["/decisions"] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("decisions-v1.json")) }
    await chart.loadDecisions(endpoint: APIClient.Endpoint(baseURL: APIClient.defaultBaseURL), symbol: "ABCD", day: day)
    #expect(chart.decisions?.decisions.map(\.action) == [.watch, .enter, .enter])
    #expect(chart.decisions?.decisions[1].observer == true)
    #expect(chart.decisions?.decisions.last?.admission == .refused)
    RouteProtocol.routes.withLock { $0.bodies["/decisions"] = nil }
    await chart.loadDecisions(endpoint: APIClient.Endpoint(baseURL: APIClient.defaultBaseURL), symbol: "ABCD", day: day)
    #expect(chart.decisions == nil)
    #expect(chart.decisionsError != nil)
  }

  @Test("Positions with a stopped, silent or unknown-state bot are flagged; a fresh running bot is not")
  func unattendedPositions() async throws {
    let cases: [(String, Bool, Unattended?)] = [
      ("stopped", false, Unattended(reason: .stopped, count: 1)),
      ("running", true, Unattended(reason: .silent, count: 1)),
      // A state from a newer bot is the unsafe side, never "running".
      ("hibernating", false, Unattended(reason: .unknown, count: 1)),
      ("hibernating", true, Unattended(reason: .silent, count: 1)),
      ("running", false, nil),
    ]
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    for (state, stale, expected) in cases {
      let body = try Self.status(botState: state, stale: stale)
      RouteProtocol.routes.withLock { $0.bodies["/status"] = body }
      await model.refreshStatus()
      #expect(model.unattendedPositions == expected, "\(state), stale \(stale)")
      let stands = expected.map { $0.reason != .unknown } ?? false
      #expect(model.pricesStand == stands, "\(state), stale \(stale)")
    }
  }

  @Test("The alarm above a section: nobody watching comes first, and Overview says a missing stop itself")
  func screenAlarm() async throws {
    let waitingClose = try Data(contentsOf: fixturesDir.appendingPathComponent("status-response-v1.close-stop-unconfirmed.json"))
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(model.headlineBeforeLoss == model.headline, "nothing was read")
    let read = { (state: String, stop: String, stale: Bool) in
      let body = try Self.status(botState: state, stale: stale) { status in
        guard var positions = status["positions"] as? [[String: Any]] else { return }
        positions[0]["stop"] = (positions[0]["stop"] as? [String: Any] ?? [:]).merging(["state": stop]) { $1 }
        status["positions"] = positions
      }
      RouteProtocol.routes.withLock { $0.bodies["/status"] = body }
      await model.refreshStatus()
    }
    try await read("running", "missing", false)
    #expect(model.screenAlarm == nil)
    model.section = .risk
    #expect(model.screenAlarm == .missingStop)
    try await read("running", "verified", false)
    #expect(model.screenAlarm == nil)
    #expect(PositionsAlarm(.missingStop, headline: Headline(text: "", severity: .alarm)).tone == .loss)
    RouteProtocol.routes.withLock { $0.bodies["/status"] = waitingClose }
    await model.refreshStatus()
    #expect(model.screenAlarm == .missingStop)
    #expect(PositionsAlarm(.missingStop, headline: model.headline).tone == .warning, "a waiting close is amber")
    let stopped = Unattended(reason: .stopped, count: 1)
    try await read("stopped", "missing", false)
    #expect(model.screenAlarm == .unattended(stopped))
    #expect(model.headlineAlarm == nil, "its own panel says it")
    model.section = .overview
    #expect(model.screenAlarm == nil, "its own panel says it")
    model.symbolsTab = .fastMovers
    #expect(model.screenAlarm == .unattended(stopped), "the Symbols screen has no such panel")
    try await read("running", "missing", false)
    #expect(model.screenAlarm == .missingStop, "nor a headline")
    model.symbolsTab = nil
    let unknown = Unattended(reason: .unknown, count: 1)
    try await read("resting", "verified", false)
    #expect(model.screenAlarm == nil && model.headlineAlarm == .unattended(unknown), "it stands in the headline's place")
    #expect(!model.headlineAddsToAlarm)
    try await read("resting", "missing", false)
    #expect(model.headlineAlarm == .unattended(unknown) && model.headlineAddsToAlarm, "the missing stop stays said")
    let answered = try #require(RouteProtocol.routes.withLock { $0.bodies["/status"] })
    let said = model.headline
    RouteProtocol.routes.withLock { $0.bodies["/status"] = nil }
    for _ in 0..<ReadFailures.shownAfter { await model.refreshStatus() }
    #expect(model.headline != said && model.headlineBeforeLoss == said)
    #expect(model.headlineAlarm == .unattended(unknown) && model.headlineAddsToAlarm, "it keeps its place without a link")
    RouteProtocol.routes.withLock { $0.bodies["/status"] = answered }
    await model.refreshStatus()
    try await read("running", "verified", true)
    #expect(model.screenAlarm == nil && model.headlineAlarm == .unattended(Unattended(reason: .silent, count: 1)))
    #expect(!model.headlineAddsToAlarm, "nothing of a silent bot is known to hold")
    try await read("resting", "verified", false)
    model.section = .risk
    #expect(model.screenAlarm == .unattended(unknown))
    model.section = .overview
    try await read("stopped", "missing", false)
    model.selectedDay = try WireDate("2026-11-13")
    #expect(model.screenAlarm == .unattended(stopped), "a recorded day has no such panel")
    try await read("resting", "verified", false)
    #expect(model.screenAlarm == .unattended(unknown) && model.headlineAlarm == nil, "nor the live headline")
    try await read("running", "missing", false)
    #expect(model.screenAlarm == .missingStop, "a recorded day's header does not say it")
    model.section = .risk
    RouteProtocol.routes.withLock { $0.bodies["/status"] = nil }
    for _ in 0..<ReadFailures.shownAfter { await model.refreshStatus() }
    #expect(model.screenAlarm == nil, "the connection banner speaks")
  }

  @Test("A command sent in one layout is answered in the other: a Duo folded meanwhile loses no outcome",
    arguments: [CommandOutcome.done, .refused])
  func outcomeReachesTheOtherLayout(outcome: CommandOutcome) async throws {
    let accepted = try Data(contentsOf: fixturesDir.appendingPathComponent("command-accepted-v1.json"))
    RouteProtocol.routes.withLock { $0.bodies["/commands/entry-stop"] = accepted }
    let before = AppModel(baseURL: APIClient.defaultBaseURL)
    await before.refreshStatus()
    await before.send(.entryStop(on: true), title: "Pause entries")
    let id = try JSONDecoder().decode(CommandAcceptedV1.self, from: accepted).command.commandId
    let answered = try Self.status(botState: "running", answering: id, outcome: outcome)
    RouteProtocol.routes.withLock { $0.bodies["/status"] = answered }
    // The other layout's model joins the same bot, and reads its first status after the outcome.
    let after = AppModel(baseURL: Self.elsewhere)
    after.connect(to: APIClient.defaultBaseURL)
    await after.refreshStatus()
    #expect(after.toast?.id == id && after.toast?.outcome == outcome && after.toast?.title == "Pause entries")
    await before.refreshStatus()
    #expect(before.toast?.outcome == nil, "said once")
  }

  @Test("A silent bot's commands are called off under cards that rest, not under a Start that works")
  func commandsCalledOff() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    #expect(!model.saysCommandsAreOff, "a bot that is heard")
    RouteProtocol.routes.withLock { $0.bodies["/status"] = try? Self.status(botState: "running", stale: true) }
    await model.refreshStatus()
    #expect(model.response?.silent == true)
    #expect(model.botCards == .start)
    #expect(!model.saysCommandsAreOff, "Start is offered and works")
    // A stop on its way keeps the cards of a running bot, which rest.
    model.desk.asking = .command(.stopBot)
    #expect(model.botCards == .entriesAndStop)
    #expect(model.saysCommandsAreOff)
    RouteProtocol.routes.withLock { $0.bodies["/status"] = nil }
    for _ in 0..<ReadFailures.shownAfter { await model.refreshStatus() }
    #expect(model.fetchError != nil)
    #expect(!model.saysCommandsAreOff, "the connection banner says it")
  }

  @Test("Each command send carries its own idempotency key")
  func sendCarriesAKey() async throws {
    let accepted = try Data(contentsOf: fixturesDir.appendingPathComponent("command-accepted-v1.json"))
    RouteProtocol.routes.withLock { $0.bodies["/commands/flatten"] = accepted }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    await model.send(.flattenSymbol("ABCD"), title: "Close ABCD position")
    await model.send(.flattenSymbol("ABCD"), title: "Close ABCD position")
    let keys = RouteProtocol.routes.withLock { $0.idempotencyKeys }.compactMap { $0 }
    #expect(keys.count == 2 && Set(keys).count == 2)
  }

  @Test("A send whose answer was lost keeps its key until the receipt settles it, never a second command")
  func lostAnswerKeepsItsKey() async throws {
    let file = { (name: String) in try Data(contentsOf: fixturesDir.appendingPathComponent(name)) }
    RouteProtocol.routes.withLock { $0.failing = ["/commands/flatten"] }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    await model.send(.flattenSymbol("ABCD"), title: "Close ABCD position")
    #expect(model.toast?.unknown == true, "a lost answer is unknown, not refused")
    #expect(model.desk.note(.command(.flattenSymbol("ABCD"))) == String(localized: CommandCardText.checkingSend))
    // Pressed again while unknown: the same key, so the API answers the first send.
    await model.send(.flattenSymbol("ABCD"), title: "Close ABCD position")
    var keys = RouteProtocol.routes.withLock { $0.idempotencyKeys }.compactMap { $0 }
    #expect(keys.count == 2 && Set(keys).count == 1)
    // The receipt says it was queued: it is awaited as any queued command.
    let receipt = try file("command-receipt-v1.json")
    RouteProtocol.routes.withLock { $0.bodies["/commands/receipt"] = receipt }
    await model.refreshStatus()
    let queued = try Wire.decoder().decode(CommandReceiptV1.self, from: receipt).accepted
    #expect(model.sent.first?.id == queued?.command.commandId)
    #expect(model.toast?.unknown == false)
    // Settled: the next press is a new decision with a new key.
    let accepted = try file("command-accepted-v1.json")
    RouteProtocol.routes.withLock {
      $0.failing = []
      $0.bodies["/commands/flatten"] = accepted
    }
    await model.send(.flattenSymbol("ABCD"), title: "Close ABCD position")
    keys = RouteProtocol.routes.withLock { $0.idempotencyKeys }.compactMap { $0 }
    #expect(keys.count == 3 && Set(keys).count == 2)
  }

  @Test("Without a network the command was not sent, whether the read before it or the send found that out",
    arguments: [true, false])
  func offlineIsNotSent(downBefore: Bool) async throws {
    let close = OperatorCommand.flattenSymbol("ABCD")
    RouteProtocol.routes.withLock {
      $0.failing = ["/commands/flatten"]
      $0.lostAs = .notConnectedToInternet
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    if downBefore { RouteProtocol.routes.withLock { $0.down = true } }
    await model.send(close, title: "Close ABCD position")
    #expect(model.desk.note(.command(close)) == String(localized: CommandCardText.notSentOffline(.mac)))
    #expect(model.toast?.unknown == false && model.toast?.outcome == .refused)
    #expect(RouteProtocol.routes.withLock { $0.idempotencyKeys.isEmpty } == downBefore)
  }

  @Test("Without a network Start was not sent")
  func offlineStart() async throws {
    RouteProtocol.routes.withLock {
      $0.bodies["/status"] = try? Self.status(botState: "stopped")
      $0.failing = ["/commands/start-bot"]
      $0.lostAs = .notConnectedToInternet
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    await model.startBot()
    #expect(model.desk.note(.start) == String(localized: CommandCardText.notSentOffline(.mac)))
  }

  @Test("A send lost with the link rests every command and Start at the first failed read, until a read answers",
    arguments: [true, false])
  func lostSendRestsCommands(start: Bool) async throws {
    RouteProtocol.routes.withLock {
      $0.bodies["/status"] = try? Self.status(botState: "stopped")
      $0.downAfterSend = true
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    #expect(model.commandsEnabled && model.canStartBot)
    if start { await model.startBot() } else { await model.send(.flattenSymbol("ABCD"), title: "Close ABCD position") }
    #expect(model.fetchError == nil, "one failed read shows nothing yet")
    #expect(!model.commandsEnabled && !model.canStartBot && model.linkRest == .noLink)
    RouteProtocol.routes.withLock { $0.down = false }
    await model.refreshStatus()
    #expect(model.commandsEnabled && model.canStartBot && !model.linkLost)
  }

  @Test("Start stands on the open positions' panel only while the bot is stopped with some open",
    arguments: [("stopped", true, true), ("stopped", false, false), ("starting", true, false), ("running", true, false)])
  func startStandsOnPanel(state: String, open: Bool, stands: Bool) async throws {
    RouteProtocol.routes.withLock {
      $0.bodies["/status"] = try? Self.status(botState: state) { if !open { $0["positions"] = [Any]() } }
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    #expect(model.status?.positions.isEmpty == !open)
    #expect(model.startStandsOnPanel == stands)
  }

  @Test("A Start whose answer was lost says its outcome is not known; only a refused one says it was not sent",
    arguments: [nil, 409, 503])
  func startNotDone(status: Int?) async throws {
    let refused = status != nil
    let refusal = try Data(contentsOf: fixturesDir.appendingPathComponent("error-v1.json"))
    RouteProtocol.routes.withLock {
      $0.bodies["/status"] = try? Self.status(botState: "stopped")
      $0.bodies["/commands/start-bot"] = refusal
      $0.statuses["/commands/start-bot"] = status
      if !refused { $0.failing = ["/commands/start-bot"] }
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    await model.startBot()
    let note = try #require(model.desk.note(.start))
    #expect((note == String(localized: L10n.Bot.outcomeNotKnown).sentence) == !refused)
    #expect(note.hasPrefix(String(localized: CommandPress.start.note(String()))) == refused)
  }

  @Test("A lost send whose next read answered leaves the link up: one failed read later is a hiccup")
  func answeredReadEndsTheLostSend() async throws {
    RouteProtocol.routes.withLock { $0.failing = ["/commands/flatten", "/commands/receipt"] }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    await model.send(.flattenSymbol("ABCD"), title: "Close ABCD position")
    #expect(model.commandsEnabled, "the read after it answered")
    RouteProtocol.routes.withLock { $0.down = true }
    await model.refreshStatus()
    #expect(model.commandsEnabled && model.linkRest == nil)
  }

  @Test("A lost send's key outlives the other layout's first join: the next press there is no new command")
  func lostKeyReachesTheOtherLayout() async throws {
    // No receipt either: the send stays unknown while the other layout's model joins and reads.
    RouteProtocol.routes.withLock { $0.failing = ["/commands/flatten", "/commands/receipt"] }
    let before = AppModel(baseURL: APIClient.defaultBaseURL)
    await before.refreshStatus()
    await before.send(.flattenSymbol("ABCD"), title: "Close ABCD position")
    let after = AppModel(baseURL: Self.elsewhere)
    after.connect(to: APIClient.defaultBaseURL)
    await after.refreshStatus()
    await after.send(.flattenSymbol("ABCD"), title: "Close ABCD position")
    let keys = RouteProtocol.routes.withLock { $0.idempotencyKeys }.compactMap { $0 }
    #expect(keys.count == 2 && Set(keys).count == 1)
  }

  @Test("A receipt that says not queued drops the key and says so")
  func lostAnswerNotQueued() async throws {
    let notQueued = try Data(contentsOf: fixturesDir.appendingPathComponent("command-receipt-v1.not-queued.json"))
    RouteProtocol.routes.withLock {
      $0.failing = ["/commands/stop-bot"]
      $0.bodies["/commands/receipt"] = notQueued
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    await model.send(.stopBot, title: "Stop bot")
    await model.refreshStatus()
    #expect(model.toast?.outcome == .refused && model.toast?.unknown == false)
    #expect(model.toast?.cause == String(localized: L10n.Bot.notQueued))
  }

  @Test("An API that serves no receipts drops a lost send's key and says the outcome is not known")
  func lostAnswerUnservedReceipt() async throws {
    var notFound = try #require(try JSONSerialization.jsonObject(with:
      Data(contentsOf: fixturesDir.appendingPathComponent("error-v1.json"))) as? [String: Any])
    notFound["error"] = "not_found"
    notFound["cause_codes"] = [Any]()
    let body = try JSONSerialization.data(withJSONObject: notFound)
    RouteProtocol.routes.withLock {
      $0.failing = ["/commands/stop-bot"]
      $0.bodies["/commands/receipt"] = body
      $0.statuses["/commands/receipt"] = 404
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    await model.send(.stopBot, title: "Stop bot")
    await model.refreshStatus()
    #expect(model.toast?.cause == String(localized: L10n.Bot.outcomeNotKnown))
    // The key went with it: the next press is a new decision with a new key.
    await model.send(.stopBot, title: "Stop bot")
    let keys = RouteProtocol.routes.withLock { $0.idempotencyKeys }.compactMap { $0 }
    #expect(keys.count == 2 && Set(keys).count == 2)
  }

  /// This Mac's clock in the age test, moved by hand.
  nonisolated static let clock = Mutex(Date.now)

  @Test("A lost send's key is never kept past the bot's command age (settings), so a later press is sent anew")
  func lostAnswerKeyAgesOut() async throws {
    Self.clock.withLock { $0 = .now }
    Container.shared.now.register { { Self.clock.withLock { $0 } } }
    RouteProtocol.routes.withLock { $0.failing = ["/commands/emergency"] }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    let keep = try #require(model.settings?.commandMaxAgeSeconds?.value)
    await model.send(.emergency, title: "Emergency")
    #expect(model.toast?.unknown == true)
    // Past the age the bot refuses the first send anyway: its old answer must not stand for a new press.
    Self.clock.withLock { $0 += NSDecimalNumber(decimal: keep).doubleValue + 1 }
    await model.send(.emergency, title: "Emergency")
    let keys = RouteProtocol.routes.withLock { $0.idempotencyKeys }.compactMap { $0 }
    #expect(keys.count == 2 && Set(keys).count == 2)
    // And a key that ages out between presses is shown as not known.
    Self.clock.withLock { $0 += NSDecimalNumber(decimal: keep).doubleValue + 1 }
    await model.refreshStatus()
    #expect(model.toast?.cause == String(localized: L10n.Bot.outcomeNotKnown))
  }

  @Test("Nothing is sent when the status read right before the send fails, even once")
  func sendNeedsAFreshRead() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    #expect(model.commandsEnabled)
    // One failed read is still hidden as a passing blip; the command must not ride on it.
    RouteProtocol.routes.withLock { $0.failing = ["/status"] }
    await model.send(.entryStop(on: true), title: "Pause entries")
    #expect(Self.sentCount() == 0)
    #expect(model.toast?.outcome == .refused)
  }

  @Test("A command being sent by one model is refused in the other (iPad layouts), never sent under a new key")
  func oneSendAcrossModels() async throws {
    let accepted = try Data(contentsOf: fixturesDir.appendingPathComponent("command-accepted-v1.json"))
    RouteProtocol.routes.withLock { $0.bodies["/commands/flatten"] = accepted }
    // The first layout's send waits at the owner check, so it is under way with no answer yet.
    let (gate, open) = AsyncStream.makeStream(of: Void.self)
    let first = AppModel(baseURL: APIClient.defaultBaseURL)
    first.ownerCheck = { _, _ in
      for await _ in gate { return true }
      return false
    }
    let second = AppModel(baseURL: APIClient.defaultBaseURL)
    await first.refreshStatus()
    await second.refreshStatus()
    let sending = Task { await first.send(.flattenSymbol("ABCD"), title: "Close ABCD position") }
    while Container.shared.commandKeys().sending.isEmpty { await Task.yield() }
    await second.send(.flattenSymbol("ABCD"), title: "Close ABCD position")
    #expect(second.toast?.outcome == .refused)
    #expect(Self.sentCount() == 0, "the other layout sent while the first send was under way")
    open.yield()
    await sending.value
    #expect(Self.sentCount() == 1)
    #expect(Container.shared.commandKeys().sending.isEmpty)
  }

  @Test("A late answer from the server before a switch never shows as the new server's")
  func lateAnswerFromTheOldServerIsDropped() async throws {
    let stale = try Self.status(botState: "running", stale: true)
    RouteProtocol.routes.withLock { $0.byHost[Self.slowHost] = ["/status": stale] }
    let gate = AnswerGate()
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token,
        transport: SlowHost(host: Self.slowHost, gate: gate, session: RouteProtocol.session()))
    }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    let late = Task { await model.refreshStatus() }
    await gate.reached()
    model.connect(to: try #require(URL(string: "http://localhost:8766")))
    gate.release()
    #expect(await late.value == false)
    #expect(model.response?.stale != true, "the old server's stale status replaced the new one's")
  }

  /// The old server of the switch tests.
  static let slowHost = "127.0.0.1"

  /// Commands sent so far (each POST carries one idempotency key).
  static func sentCount() -> Int { RouteProtocol.routes.withLock { $0.idempotencyKeys.count } }

  @Test("A flatten press only asks; the model holds the question, and only the yes sends it, once")
  func flattenAsksBeforeSending() async throws {
    RouteProtocol.routes.withLock { $0.bodies["/commands/flatten"] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("command-accepted-v1.json")) }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    model.press(.flatten(symbol: "ABCD"), in: .window)
    let question = try #require(model.confirming, "a press opens its question")
    #expect(question.action == .flatten(symbol: "ABCD") && question.place == .window)
    // The question lives in the model, not in the view that asked: status reads (which redraw
    // and can rebuild Overview's cards) leave it open, and nothing is sent meanwhile.
    await model.refreshStatus()
    await model.refreshStatus()
    #expect(model.confirming == question)
    #expect(Self.sentCount() == 0, "nothing is sent before the yes")
    let send = try #require(model.accept(question), "the yes to the open question sends")
    #expect(model.confirming == nil, "accepting closes the question in the same step")
    #expect(model.accept(question) == nil, "a second yes to the same question sends nothing")
    await send.value
    #expect(Self.sentCount() == 1)
  }

  @Test("Only the open question is accepted: a cancelled or replaced one sends nothing")
  func onlyTheOpenQuestionSends() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    model.press(.flatten(symbol: "ABCD"), in: .window)
    let cancelled = try #require(model.confirming)
    model.withdraw(cancelled)
    #expect(model.accept(cancelled) == nil)
    model.press(.stopBot, in: .window)
    let older = try #require(model.confirming)
    model.press(.closeAll, in: .window)
    let newer = try #require(model.confirming)
    #expect(model.accept(older) == nil, "a replaced question sends nothing")
    #expect(model.confirming == newer, "and leaves the newer one open")
    model.withdraw(newer)
    #expect(Self.sentCount() == 0)
  }

  @Test("A press whose question already stands leaves it as it is; one of another command, place or answer asks anew")
  func theSameQuestionStands() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    model.press(.stopBot, in: .window, held: true)
    let asked = try #require(model.confirming)
    model.press(.stopBot, in: .window, held: true)
    #expect(model.confirming?.id == asked.id, "its sheet stays open")
    model.press(.stopBot, in: .settings, held: true)
    let elsewhere = try #require(model.confirming)
    #expect(elsewhere.id != asked.id && elsewhere.place == .settings)
    model.press(.closeAll, in: .settings)
    #expect(model.confirming?.action == .closeAll)
    // Asked with nothing open, then a position is bought: the next press offers the choice.
    let open = RouteProtocol.routes.withLock { $0.bodies["/status"] }
    let none = try Self.status(botState: "running") { $0["positions"] = [[String: Any]]() }
    RouteProtocol.routes.withLock { $0.bodies["/status"] = none }
    await model.refreshStatus()
    model.press(.stopBot, in: .window)
    #expect(model.confirming?.stop == .confirm)
    RouteProtocol.routes.withLock { $0.bodies["/status"] = open }
    await model.refreshStatus()
    model.press(.stopBot, in: .window)
    #expect(model.confirming?.stop == .choose(symbols: ["ABCD", "EFGH"]))
    #expect(Self.sentCount() == 0)
  }

  @Test("Stop bot with positions open asks to choose; only an answer with a mode sends, once")
  func stopBotWithPositionsAsksToChoose() async throws {
    RouteProtocol.routes.withLock { $0.bodies["/commands/stop-bot"] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("command-accepted-v1.stop-close-and-stop.json")) }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    model.press(.stopBot, in: .window)
    let question = try #require(model.confirming)
    #expect(question.stop == .choose(symbols: ["ABCD", "EFGH"]))
    #expect(model.accept(question) == nil, "a choice without an answer sends nothing")
    #expect(model.confirming == question, "and stays open")
    model.withdraw(question)
    #expect(model.accept(question, mode: .closeAndStop) == nil, "a withdrawn choice sends nothing")
    #expect(Self.sentCount() == 0)
    model.press(.stopBot, in: .window)
    let asked = try #require(model.confirming)
    let send = try #require(model.accept(asked, mode: .closeAndStop))
    await send.value
    #expect(Self.sentCount() == 1)
    #expect(RouteProtocol.routes.withLock { $0.paths }.filter { $0 == "/commands/stop-bot" }.count == 1)
  }

  @Test("Stop's open choice names the positions open now, and an answer to an earlier list sends nothing")
  func stopChoiceFollowsThePositions() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    model.press(.stopBot, in: .window)
    let first = try #require(model.confirming)
    await model.refreshStatus()
    #expect(model.confirming == first, "the same positions leave the question as it was")
    func reads(_ edit: ([[String: Any]]) -> [[String: Any]]) async throws {
      let body = try Self.status(botState: "running") { status in
        status["positions"] = edit(status["positions"] as? [[String: Any]] ?? [])
      }
      RouteProtocol.routes.withLock { $0.bodies["/status"] = body }
      await model.refreshStatus()
    }
    try await reads { open in open + open.map { $0.merging(["symbol": "WXYZ"]) { $1 } } }
    let now = try #require(model.confirming)
    #expect(now.stop == .choose(symbols: ["ABCD", "WXYZ"]))
    #expect(now.id == first.id, "the same sheet stays open")
    #expect(model.accept(first, mode: .closeAndStop) == nil, "a hold for the earlier list sells nothing")
    #expect(model.confirming == now)
    try await reads { _ in [] }
    #expect(model.confirming == nil, "nothing is left to choose")
    #expect(Self.sentCount() == 0)
    try await reads { $0 }
    model.press(.stopBot, in: .window)
    let earlier = try #require(model.confirming)
    try await reads { open in open + open.map { $0.merging(["symbol": "WXYZ"]) { $1 } } }
    model.withdraw(earlier)
    #expect(model.confirming == nil, "Cancel closes the question whatever it names by then")
  }

  /// A model with a current status and a flatten question open in `place`.
  static func modelAsking(in place: CommandPlace = .window) async throws -> AppModel {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    model.press(.flatten(symbol: "ABCD"), in: place)
    _ = try #require(model.confirming)
    return model
  }

  @Test("A question closes when its window or panel closes, and only there")
  func questionClosesWithItsPlace() async throws {
    let model = try await Self.modelAsking(in: .menuBar)
    model.withdrawQuestion(in: .window)
    #expect(model.confirming != nil, "the main window closing leaves the panel's question")
    model.withdrawQuestion(in: .menuBar)
    #expect(model.confirming == nil, "the panel closing withdraws its question: it never reappears")
  }

  @Test("A question closes on a stale status")
  func questionClosesOnStaleStatus() async throws {
    let model = try await Self.modelAsking()
    RouteProtocol.routes.withLock { $0.bodies["/status"] = try? Self.status(botState: "running", stale: true) }
    await model.refreshStatus()
    #expect(model.confirming == nil)
  }

  @Test("A question closes once status reads keep failing")
  func questionClosesOnFailedRead() async throws {
    let model = try await Self.modelAsking()
    RouteProtocol.routes.withLock { $0.bodies["/status"] = nil }
    for _ in 0..<ReadFailures.shownAfter { await model.refreshStatus() }
    #expect(model.fetchError != nil)
    #expect(model.confirming == nil)
  }

  @Test("Failed reads in a row keep the last known status under a banner, with commands off")
  func failedReadKeepsLastKnownData() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    #expect(model.connectionState == .connected)
    #expect(model.commandsEnabled)
    let answer = RouteProtocol.routes.withLock { $0.bodies["/status"] }
    RouteProtocol.routes.withLock { $0.bodies["/status"] = nil }
    await model.refreshStatus()
    #expect(model.connectionState == .connected, "one failed poll between answers is no outage")
    #expect(model.headline.severity != .alarm)
    for _ in 1..<ReadFailures.shownAfter { await model.refreshStatus() }
    #expect(model.connectionState.isLastKnown, "the last good read is kept and named as last known")
    #expect(model.status != nil, "the screens keep the last known data")
    #expect(!model.commandsEnabled, "commands that need a live bot stay off")
    #expect(model.headline.severity == .alarm)
    #expect(model.connectionMessage?.reason != nil, "the cause is kept for the technical details")
    #expect(model.connectionMessage?.kind == .reconnecting)
    #expect(await !model.tryNow(), "Try now says there is still no answer")
    RouteProtocol.routes.withLock { $0.bodies["/status"] = answer }
    #expect(await model.tryNow(), "Try now that gets an answer brings the link back")
    #expect(model.connectionMessage == nil)
  }

  @Test("A question closes when commands turn off for a recorded day")
  func questionClosesOnRecordedDay() async throws {
    let model = try await Self.modelAsking()
    model.selectedDay = WireDate(newYorkDateOf: model.botNow.addingTimeInterval(-Self.daySeconds))
    #expect(!model.commandsEnabled)
    #expect(model.confirming == nil)
  }

  /// Seconds in a day, to name yesterday.
  static let daySeconds: TimeInterval = 86_400

  @Test("A question closes when the API address changes")
  func questionClosesOnAddressSwitch() async throws {
    let model = try await Self.modelAsking()
    model.connect(to: try #require(URL(string: "http://127.0.0.1:9")))
    #expect(model.confirming == nil)
  }

  @Test("A question closes when the demo day is switched")
  func questionClosesOnDemoSwitch() async throws {
    let model = try await Self.modelAsking()
    model.setDemoDay(true)
    #expect(model.confirming == nil)
  }

  @Test("Cancel sends nothing; each press is its own question; nothing is asked while commands are off")
  func withdrawnQuestionsSendNothing() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    model.press(.flatten(symbol: "ABCD"), in: .window)
    #expect(model.confirming == nil, "no status yet: commands are off, so nothing is asked")
    await model.refreshStatus()
    model.press(.closeAll, in: .window)
    let first = try #require(model.confirming)
    model.withdraw(first)
    #expect(model.confirming == nil)
    model.press(.closeAll, in: .window)
    let second = try #require(model.confirming)
    #expect(second != first, "a second press is a new question")
    model.withdraw(first)
    #expect(model.confirming == second, "closing an old question leaves the newer one open")
    model.withdraw(second)
    #expect(Self.sentCount() == 0)
  }

  @Test("Start is offered only when no current status says the bot is alive; it is sent once")
  func startBot() async throws {
    RouteProtocol.routes.withLock { $0.bodies["/commands/start-bot"] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("bot-start-v1.json")) }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(!model.canStartBot, "no answer from the API yet")
    RouteProtocol.routes.withLock { $0.bodies["/status"] = try? Self.status(botState: "running") }
    await model.refreshStatus()
    #expect(!model.canStartBot && model.canStopBot)
    RouteProtocol.routes.withLock { $0.bodies["/status"] = try? Self.status(botState: "running", stale: true) }
    await model.refreshStatus()
    #expect(model.canStartBot, "a stale status proves nothing about the bot now")
    RouteProtocol.routes.withLock { $0.bodies["/status"] = try? Self.status(botState: "stopped") }
    await model.refreshStatus()
    #expect(model.canStartBot && !model.canStopBot)
    await model.startBot()
    #expect(model.startCard.phase == .loading, "accepted is not started: the bot has not said it runs")
    #expect(!model.canStartBot, "a start on its way is not asked again")
    #expect(RouteProtocol.routes.withLock { $0.idempotencyKeys }.count == 1)
  }

  @Test("The configuration file is read; a failed read clears it")
  func configFile() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    RouteProtocol.routes.withLock { $0.bodies["/config"] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("config-v1.json")) }
    await model.refreshConfig()
    #expect(model.config?.valid == true && model.config?.sections.isEmpty == false)
    RouteProtocol.routes.withLock { $0.bodies["/config"] = nil }
    await model.refreshConfig()
    #expect(model.config == nil && model.configError != nil)
  }

  @Test("Flatten of one symbol closes only that symbol; Close all is the API's emergency command")
  func actionsMapToCommands() {
    #expect(BotAction.flatten(symbol: "ABCD").command == .flattenSymbol("ABCD"))
    #expect(BotAction.closeAll.command == .emergency)
    #expect(BotAction.stopBot.command == .stopBot)
    #expect(BotAction.pauseEntries.command == .entryStop(on: true))
    #expect(BotAction.resumeEntries.command == .entryStop(on: false))
    #expect(BotAction.soldByHand(symbol: "ABCD").command == .soldByHand("ABCD"))
    #expect(BotAction.soldByHand(symbol: "ABCD").press == .hold(seconds: Tokens.Hold.closeSeconds))
  }

  @Test("Every command that closes or stops asks first; pausing and resuming act at once")
  func closingAndStoppingAsk() {
    for action in [BotAction.flatten(symbol: "ABCD"), .closeAll, .stopBot, .soldByHand(symbol: "ABCD")] {
      #expect(action.needsConfirmation && action.isDestructive)
    }
    #expect(!BotAction.pauseEntries.needsConfirmation && !BotAction.resumeEntries.needsConfirmation)
  }

  @Test("A working entry shows on the live day; Cancel entry asks, then cancels only its symbol")
  func workingEntryAndCancelEntry() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    RouteProtocol.routes.withLock { $0.bodies["/status"] = try? Data(contentsOf:
      fixturesDir.appendingPathComponent("status-response-v1.working-entry.json")) }
    await model.refreshStatus()
    let row = try #require(model.entryRows.first)
    #expect(model.entryRows.count == 1)
    #expect(row.symbol == "KLMN" && row.phase == .working)
    let action = BotAction.cancelEntry(row)
    #expect(action.command == .cancelEntry("KLMN"))
    #expect(action.needsConfirmation && action.isDestructive && action.tier == .destructive)
    #expect(action.keepLabel.key == EntryText.keep.key)
    #expect(BotAction.stopBot.keepLabel.key == L10n.Common.cancel.key)
    #expect(action.question == String(localized: EntryText.question("KLMN")))
    #expect(action.inFlightTitle.key == OperatorCommand.cancelEntry("KLMN").inFlightTitle.key)
    RouteProtocol.routes.withLock { $0.bodies["/status"] = nil }
  }

  @Test("Close all says it is closing the positions while it is on its way")
  func closeAllInFlightTitle() {
    #expect(BotAction.closeAll.inFlightTitle.key == OperatorCommand.flatten.inFlightTitle.key)
    #expect(BotAction.stopBot.inFlightTitle.key == OperatorCommand.stopBot.inFlightTitle.key)
  }

  @Test("Commands are sorted into the design's tiers")
  func actionsHaveTheirTiers() {
    #expect(BotAction.pauseEntries.tier == .secondary(.warning))
    #expect(BotAction.resumeEntries.tier == .secondary(.accent))
    #expect(BotAction.soldByHand(symbol: "ABCD").tier == .secondary(.warning))
    #expect(BotAction.soldByHand(symbol: "ABCD").tone == .warning)
    for action in [BotAction.flatten(symbol: "ABCD"), .closeAll, .stopBot] {
      #expect(action.tier == .destructive)
    }
  }

  /// A chart-v1 page of ABCD in 1h over 5d, one bar per start, served for `before` (nil: the
  /// newest page), with `nextBefore` as its paging.
  static func rangePage(_ starts: [String], before: String?, nextBefore: String?) throws -> Data {
    let quoted = { (value: String?) in value.map { "\"\($0)\"" } ?? "null" }
    let items = starts.map { start in
      """
      {"start": "\(start)", "open": "10", "high": "10", "low": "10", "close": "10", "volume": "100",
       "extended": false}
      """
    }
    let json = """
      {"symbol": "ABCD", "interval": "1h", "range": "5d", "source": "demo", "cached_at": null, "cause": null,
       "bars": [\(items.joined(separator: ","))], "before": \(quoted(before)),
       "next_before": \(quoted(nextBefore)), "api_version": 1}
      """
    return Data(json.utf8)
  }

  static let newestStarts = ["2026-11-16T14:30:00.000Z", "2026-11-16T15:30:00.000Z"]
  static let olderStart = "2026-11-13T20:00:00.000Z"
  static let newestBefore = "2026-11-16"
  static let olderBefore = "2026-11-13"

  /// A chart model showing the newest 5d page of ABCD in 1h, which pages on before `newestBefore`.
  func pagedChart() async throws -> ChartModel {
    let newest = try Self.rangePage(Self.newestStarts, before: nil, nextBefore: Self.newestBefore)
    let older = try Self.rangePage([Self.olderStart], before: Self.newestBefore, nextBefore: Self.olderBefore)
    RouteProtocol.routes.withLock {
      $0.bodies["/chart"] = newest
      $0.olderCharts[Self.newestBefore] = older
    }
    let chart = ChartModel()
    await chart.loadRange(endpoint: Self.endpoint, symbol: "ABCD", interval: .h1, range: .fiveDays)
    #expect(chart.hasOlder)
    return chart
  }

  static let endpoint = APIClient.Endpoint(baseURL: APIClient.defaultBaseURL)

  @Test("An older page goes in front and redraws; a re-read of the range keeps it and its paging")
  func olderPageJoins() async throws {
    let chart = try await pagedChart()
    let first = chart.revision
    await chart.loadOlder(endpoint: Self.endpoint, symbol: "ABCD", interval: .h1, range: .fiveDays)
    let joined = try #require(chart.rangeChart)
    #expect(joined.bars.map(\.start.date) == (try ([Self.olderStart] + Self.newestStarts).map { try WireTime($0).date }))
    #expect(joined.nextBefore == (try WireDate(Self.olderBefore)))
    #expect(chart.revision > first)
    #expect(RouteProtocol.routes.withLock { $0.befores } == [Self.newestBefore])
    await chart.loadRange(endpoint: Self.endpoint, symbol: "ABCD", interval: .h1, range: .fiveDays)
    #expect(chart.rangeChart == joined, "a fresh newest page dropped the pages read before it")
  }

  @Test("On a recorded day a range is the page that ends on that day, never the latest one")
  func rangeOfARecordedDay() async throws {
    let past = try Self.rangePage([Self.olderStart], before: Self.newestBefore, nextBefore: Self.olderBefore)
    RouteProtocol.routes.withLock { $0.olderCharts[Self.newestBefore] = past }
    let chart = ChartModel()
    let day = try WireDate("2026-11-15")
    await chart.loadRange(endpoint: Self.endpoint, symbol: "ABCD", interval: .h1, range: .fiveDays, through: day)
    #expect(RouteProtocol.routes.withLock { $0.befores } == [Self.newestBefore])
    let start = try WireTime(Self.olderStart).date
    #expect(chart.rangeChart?.bars.map(\.start.date) == [start])
  }

  @Test("A read for another symbol, interval or range than the one shown asks nothing and changes nothing")
  func olderPageOfAnotherChart() async throws {
    let chart = try await pagedChart()
    let shown = chart.rangeChart
    let revision = chart.revision
    await chart.loadOlder(endpoint: Self.endpoint, symbol: "EFGH", interval: .h1, range: .fiveDays)
    await chart.loadOlder(endpoint: Self.endpoint, symbol: "ABCD", interval: .d1, range: .fiveDays)
    await chart.loadOlder(endpoint: Self.endpoint, symbol: "ABCD", interval: .h1, range: .oneMonth)
    #expect(RouteProtocol.routes.withLock { $0.befores }.isEmpty)
    #expect(chart.rangeChart == shown && chart.revision == revision)
  }

  @Test("A failed older read leaves the chart as it was")
  func olderPageFails() async throws {
    let chart = try await pagedChart()
    RouteProtocol.routes.withLock { $0.olderCharts = [:] }
    let shown = chart.rangeChart
    let revision = chart.revision
    await chart.loadOlder(endpoint: Self.endpoint, symbol: "ABCD", interval: .h1, range: .fiveDays)
    #expect(RouteProtocol.routes.withLock { $0.befores } == [Self.newestBefore])
    #expect(chart.rangeChart == shown && chart.revision == revision)
  }

  @Test("An older page whose paging moved during its read is dropped")
  func olderPageAfterThePagingMoved() async throws {
    let chart = try await pagedChart()
    let gate = AnswerGate()
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token,
        transport: SlowOlderPages(gate: gate, session: RouteProtocol.session()))
    }
    let moved = try Self.rangePage(Self.newestStarts, before: nil, nextBefore: Self.olderBefore)
    let late = Task { await chart.loadOlder(endpoint: Self.endpoint, symbol: "ABCD", interval: .h1, range: .fiveDays) }
    await gate.reached()
    RouteProtocol.routes.withLock { $0.bodies["/chart"] = moved }
    await chart.loadRange(endpoint: Self.endpoint, symbol: "ABCD", interval: .h1, range: .fiveDays)
    let shown = chart.rangeChart
    #expect(shown?.nextBefore == (try WireDate(Self.olderBefore)))
    gate.release()
    await late.value
    #expect(chart.rangeChart == shown, "a page for the old paging went in front")
  }

  @Test("The chart builds its plot once per new bars or timeframe; an unchanged read reuses it")
  func chartPlotIsCached() async throws {
    let chart = ChartModel()
    let day = try WireDate("2026-11-16")
    #expect(chart.plot(timeframe: .m1) == nil)
    await chart.load(endpoint: APIClient.Endpoint(baseURL: APIClient.defaultBaseURL), symbol: "ABCD", day: day)
    let first = try #require(chart.plot(timeframe: .m1))
    #expect(chart.holds("ABCD") && !chart.holds("WXYZ"), "one symbol's candles under another's name")
    #expect(chart.plot(timeframe: .m1)?.revision == first.revision)
    await chart.load(endpoint: APIClient.Endpoint(baseURL: APIClient.defaultBaseURL), symbol: "ABCD", day: day)
    #expect(chart.revision == first.revision, "the same bars read again must not redraw the chart")
    #expect(chart.plot(timeframe: .m5)?.timeframe == .m5)
    chart.clear()
    #expect(chart.plot(timeframe: .m1) == nil)
    await chart.load(endpoint: APIClient.Endpoint(baseURL: APIClient.defaultBaseURL), symbol: "ABCD", day: day)
    #expect(try #require(chart.plot(timeframe: .m1)).revision > first.revision)
  }
  @Test("Ornaments move only while the bot runs with fresh live status, and never with Reduce Motion")
  func ornamentsFollowTheBot() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(!model.ornamentsMove(reduceMotion: false), "no status yet")
    let cases: [(String, Bool, Bool)] = [("running", false, true), ("running", true, false), ("stopped", false, false)]
    for (state, stale, moves) in cases {
      let body = try Self.status(botState: state, stale: stale)
      RouteProtocol.routes.withLock { $0.bodies["/status"] = body }
      await model.refreshStatus()
      #expect(model.ornamentsMove(reduceMotion: false) == moves, "\(state), stale \(stale)")
      #expect(!model.ornamentsMove(reduceMotion: true))
    }
    // A recorded day: the ornaments stand still even while the bot runs.
    model.selectedDay = try WireDate("2020-01-02")
    #expect(!model.ornamentsMove(reduceMotion: false))
  }

  @Test("Only a running bot free to buy waits for a setup: not one stopped, silent or closed for entries")
  func emptyPositionsWaitForASetup() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(!model.waitsForSetup, "no status yet")
    let cases = [("running", false, true), ("running", true, false), ("stopped", false, false), ("stopping", false, false),
      ("starting", false, false), ("a-newer-state", false, false)]
    for (state, stale, waits) in cases {
      for blocked in [false, true] {
        let body = try Self.status(botState: state, stale: stale) { if !blocked { $0["entry_block"] = NSNull() } }
        RouteProtocol.routes.withLock { $0.bodies["/status"] = body }
        await model.refreshStatus()
        #expect(model.runsNow == waits, "\(state), stale \(stale)")
        #expect(model.waitsForSetup == (waits && !blocked), "\(state), stale \(stale), blocked \(blocked)")
      }
    }
  }

  @Test("A click on the event strip opens the Overview at the event's journal line, once; leaving it ends the mark")
  func eventStripOpensTheJournal() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    let status = try #require(model.status)
    let event = try #require(Board.events(status).first)
    model.section = .risk
    model.showInJournal(event.id)
    #expect(model.section == .overview && model.symbolsTab == nil)
    #expect(model.journalFocus == event && model.journalReveal)
    // The quiet item offers nothing to open; it and an id the strip no longer shows change nothing.
    let quiet = TickerItem(id: AppModel.quietTickerID, tag: "", text: "", tone: .muted)
    #expect(!AppModel.tickerOpens([quiet]))
    #expect(AppModel.tickerOpens([quiet, TickerItem(id: event.id, tag: "", text: "", tone: .teal)]))
    model.journalReveal = false
    model.showInJournal(AppModel.quietTickerID)
    model.showInJournal("gone")
    #expect(model.journalFocus == event && !model.journalReveal)
    // A screen over the Overview, or another section, ends the mark.
    model.symbolsTab = .fastMovers
    #expect(model.journalFocus == nil)
    model.showInJournal(event.id)
    model.section = .chart
    #expect(model.journalFocus == nil && !model.journalReveal)
  }

  @Test("The count of blocked entries opens the Lab at it, once; leaving the Lab ends the request")
  func theBlockedCountOpensTheLab() {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    model.section = .trades
    model.showRefusals()
    #expect(model.section == .lab && model.refusalsReveal)
    model.section = .lab
    #expect(model.refusalsReveal)
    model.section = .trades
    #expect(!model.refusalsReveal)
  }

  @Test("Today's tile pulses for a trade or a position, not for another read of the same day")
  func todayEvent() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    #expect(model.todayEvent == nil)
    await model.refreshStatus()
    let first = try #require(model.todayEvent)
    await model.refreshStatus()
    #expect(model.todayEvent == first, "the same trading read again is no event")
    let body = try Self.status(botState: "running")
    RouteProtocol.routes.withLock { $0.bodies["/status"] = body }
    await model.refreshStatus()
    #expect(model.todayEvent != first, "a position closed is an event")
  }

  @Test("An open position's dot pulses for a fill or a stop, never for a newer price")
  func positionEvent() async throws {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await model.refreshStatus()
    let row = try #require(model.positions.first)
    let moved = PositionRow(position: row.position, lastBarClose: (row.lastBarClose ?? 0) + 1,
      lastBarAt: row.lastBarAt, closes: row.closes, latestClose: row.latestClose)
    #expect(moved.event == row.event)
    var status = try #require(JSONSerialization.jsonObject(with: Self.twoPositionStatus()) as? [String: Any])
    var inner = try #require(status["status"] as? [String: Any])
    var positions = try #require(inner["positions"] as? [[String: Any]])
    var stop = try #require(positions[0]["stop"] as? [String: Any])
    stop["state"] = stop["state"] as? String == "verified" ? "pending" : "verified"
    positions[0]["stop"] = stop
    inner["positions"] = positions
    status["status"] = inner
    let body = try JSONSerialization.data(withJSONObject: status)
    RouteProtocol.routes.withLock { $0.bodies["/status"] = body }
    await model.refreshStatus()
    #expect(try #require(model.positions.first).event != row.event)
  }

  @Test("The chart's LIVE dot pulses for a new bar, not for the same bars read again")
  func newestBar() async throws {
    let chart = ChartModel()
    let day = try WireDate("2026-11-16")
    #expect(chart.newestBar == nil)
    await chart.load(endpoint: APIClient.Endpoint(baseURL: APIClient.defaultBaseURL), symbol: "ABCD", day: day)
    let first = try #require(chart.newestBar)
    await chart.load(endpoint: APIClient.Endpoint(baseURL: APIClient.defaultBaseURL), symbol: "ABCD", day: day)
    #expect(chart.newestBar == first)
  }

  @Test("The chart says LIVE only once a bar was read, and only while the prices are fresh")
  func liveAfterTheFirstBar() async throws {
    let chart = ChartModel()
    #expect(!chart.barsAreLive(true))
    await chart.load(endpoint: APIClient.Endpoint(baseURL: APIClient.defaultBaseURL), symbol: "ABCD",
      day: try WireDate("2026-11-16"))
    #expect(chart.barsAreLive(true) && !chart.barsAreLive(false))
  }

  /// Paths asked of the network since the last `forgetPaths`.
  static func asked() -> [String] { RouteProtocol.routes.withLock { $0.paths } }
  static func forgetPaths() { RouteProtocol.routes.withLock { $0.paths = [] } }

  /// Every read the windows make, the Settings window's own ones too.
  static func readEverything(_ model: AppModel) async {
    _ = await model.refreshStatus()
    await model.refreshSettings()
    await model.refreshAlerts()
    await model.refreshConfig()
    await model.refreshJobs()
    await model.refreshSystem()
    await model.refreshAccount()
  }

  /// A kept sign-in with the bot, its tokens in memory, renewals through the stub network.
  static func signInHeld() async throws {
    let answer = try Wire.decoder().decode(SessionV1.self, from: Data(Self.sessionBody.utf8))
    let session = BotSession(keychain: Keychain(items: HeldItems()), transport: RouteProtocol.session(),
      keys: EnclaveKeys(), now: { Date() })
    #expect(await session.signedIn(answer))
    Container.shared.botSession.register { session }
  }

  /// The bot's answer to a sign-in (docs/api.md, POST /session): an access token for 900 s.
  static let sessionBody = #"{"access_token":"a1","access_expires_in":900,"refresh_token":"r1","#
    + #""refresh_expires_in":2592000,"api_version":1}"#
  /// Rounds of `pollPause` a polling loop waits for: the first read sent, or the last one finished.
  static let pollRounds = 100
  static let pollPause = Duration.milliseconds(20)

  @Test("Nothing at all is sent to the bot's address before sign-in, the Settings window's reads too")
  func nothingIsSentBeforeSignIn() async {
    let model = AppModel(baseURL: BotAddress.url)
    model.start()
    await Self.readEverything(model)
    model.stop()
    #expect(Self.asked().isEmpty)
  }

  @Test("Reads start on the live socket after sign-in, none as plain HTTP, and stop on sign-out")
  func readsFollowTheSignIn() async throws {
    let network = RouteProtocol.session()
    Container.shared.urlSession.register { network }
    try await Self.signInHeld()
    let dialer = CountingDialer()
    Container.shared.liveSocket.register {
      LiveSocket(baseURL: BotAddress.url, session: Container.shared.botSession(), dialer: dialer,
        http: network)
    }
    let model = AppModel(baseURL: BotAddress.url)
    model.start()
    model.use(signedIn: true)
    for _ in 0..<Self.pollRounds where dialer.opened.isEmpty { try await Task.sleep(for: Self.pollPause) }
    let upgrade = try #require(dialer.opened.first)
    #expect(upgrade.url?.path == "/live")
    #expect(upgrade.value(forHTTPHeaderField: "Authorization") == "Bearer a1")
    #expect(!Self.asked().contains("/status"))
    model.use(signedIn: false)
    // A request sent before the sign-out may still be on its way to the stub, which records it
    // only when it loads: it must land before the count starts over.
    for _ in 0..<Self.pollRounds {
      if await network.allTasks.isEmpty { break }
      try await Task.sleep(for: Self.pollPause)
    }
    let open = await network.allTasks.compactMap { $0.originalRequest?.url?.path }
    try #require(open.isEmpty, "still open: \(open)")
    Self.forgetPaths()
    await Self.readEverything(model)
    model.stop()
    await Container.shared.liveSocket().stop()
    #expect(Self.asked().isEmpty)
  }

  @Test("Turning the demo day off before sign-in sends nothing; the demo day never uses the network")
  func demoDayOffBeforeSignInSendsNothing() async {
    let model = AppModel(baseURL: BotAddress.url, demoDay: true)
    await Self.readEverything(model)
    model.setDemoDay(false)
    await Self.readEverything(model)
    #expect(Self.asked().isEmpty)
  }

  @Test("A development address needs no sign-in: its reads are sent as before")
  func developmentAddressIsRead() async {
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    await Self.readEverything(model)
    #expect(Self.asked().contains("/status"))
  }
}

/// One Keychain item in memory, for a sign-in kept by a test.
final class HeldItems: KeychainItems {
  private let stored = Mutex<Data?>(nil)

  func copy(_ query: [String: Any]) -> Data? { stored.withLock { $0 } }

  func update(_ query: [String: Any], _ attributes: [String: Any]) -> OSStatus {
    stored.withLock { $0 = attributes[kSecValueData as String] as? Data }
    return errSecSuccess
  }

  func add(_ item: [String: Any]) -> OSStatus {
    stored.withLock { $0 = item[kSecValueData as String] as? Data }
    return errSecSuccess
  }

  func delete(_ query: [String: Any]) -> OSStatus {
    stored.withLock { $0 = nil }
    return errSecSuccess
  }
}
