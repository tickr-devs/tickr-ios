#if DEBUG
import Foundation
import TickrKit

/// Xcode previews of the screens with realistic data and no running bot: the API client's
/// URLSession is replaced (through Factory) by one that answers every read from the repository's
/// contract fixtures (tests/api/fixtures). Debug builds only.
enum PreviewAPI {
  /// Environment variable that makes the app read the fixtures instead of a running bot (the UI
  /// tests set it; debug builds only). Not a launch argument: AppKit takes an unknown argument for
  /// a file to open and then opens no main window.
  static let fixturesKey = "TICKR_FIXTURES"
  /// Environment variable that names the status fixture to answer with instead of the running
  /// bot's (`FixtureProtocol.statusFile`), e.g. a stopped bot's.
  static let statusKey = "TICKR_FIXTURES_STATUS"
  /// Environment variable that opens a second position (`FixtureProtocol.withSecondPosition`), so
  /// what stands only with two or more, as Close all, shows.
  static let secondPositionKey = "TICKR_FIXTURES_SECOND_POSITION"
  /// Size of a previewed main-window screen, in points.
  static let windowWidth: CGFloat = 1280
  static let windowHeight: CGFloat = 820

  /// Whether the app was launched with `fixturesKey` set, so it shows fixture data.
  static var servesFixtures: Bool {
    ProcessInfo.processInfo.environment[fixturesKey] != nil
  }

  /// Serve the API from the fixtures when the app was launched with `fixturesKey` set.
  static func serveFixturesIfAsked() {
    guard servesFixtures else { return }
    Container.shared.urlSession.register { FixtureProtocol.session() }
  }

  /// The app model as the screens see it, reading the fixtures.
  @MainActor
  static func model() -> AppModel {
    Container.shared.urlSession.register { FixtureProtocol.session() }
    let model = AppModel(baseURL: APIClient.defaultBaseURL)
    // A preview has no launch opening; its cards rise at once.
    model.openingPlayed = true
    model.start()
    return model
  }

  /// The decisions fixture, as the Chart's inspector shows it.
  static func decisions() -> DecisionsV1? {
    let url = FixtureProtocol.folder.appendingPathComponent(FixtureProtocol.decisionsFile)
    guard let data = try? Data(contentsOf: url) else { return nil }
    return try? Wire.decoder().decode(DecisionsV1.self, from: data)
  }
}

/// Answers each API read with its fixture file; anything else is a 404.
final class FixtureProtocol: URLProtocol {
  /// The fixtures folder, found from this file's place in the repository.
  static let folder = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()  // Previews
    .deletingLastPathComponent()  // Tickr
    .deletingLastPathComponent()  // macos
    .deletingLastPathComponent()  // apps
    .deletingLastPathComponent()  // repository root
    .appendingPathComponent(fixturesPath)
  /// Where the contract fixtures live, from the repository root.
  static let fixturesPath = "tests/api/fixtures"
  /// API paths and the fixture each answers with (docs/api.md).
  static let statusPath = "/status"
  static let statusFile = "status-response-v1.json"
  static let settingsPath = "/settings"
  static let settingsFile = "settings-v1.json"
  static let daysPath = "/days"
  static let daysFile = "days-v1.json"
  static let dayFile = "day-v1.json"
  /// Each recorded day's document by its date, as the API answers GET /days/<date>: the fixtures'
  /// live day with its trades, and a day without trades. Any other date has no fixture and is
  /// answered 404, as a day the API cannot read (the day's unavailable state). One document for
  /// every date showed the live day's trades under whatever past day was picked.
  static let dayFiles = ["2026-11-16": dayFile, "2026-11-13": "day-v1.empty.json"]
  static let barsPath = "/bars"
  static let barsFile = "bars-v1.json"
  static let chartPath = "/chart"
  static let chartFile = "chart-v1.json"
  static let pendingPath = "/commands/pending"
  static let pendingFile = "pending-commands-v1.json"
  static let accountPath = "/account"
  static let accountFile = "account-response-v1.json"
  static let decisionsPath = "/decisions"
  static let decisionsFile = "decisions-v1.json"
  static let skippedPath = "/skipped"
  static let skippedFile = "skipped-v1.json"
  static let performancePath = "/performance"
  static let performanceFile = "performance-v1.json"
  static let flowPath = "/flow"
  static let flowFile = "flow-v1.json"
  static let watchingPath = "/watching"
  static let watchingFile = "watching-v1.json"
  static let symbolsPath = "/symbols"
  static let symbolsFile = "symbols-v1.json"
  static let moversPath = "/movers"
  static let moversFile = "movers-v1.json"
  static let jobsPath = "/jobs"
  static let jobsFile = "jobs-v1.json"
  static let labReplayPath = "/lab/replay"
  static let labReplayFile = "lab-replay-v1.json"
  static let tradeWhatIfPath = "/trades/whatif"
  static let tradeWhatIfFile = "trade-whatif-v1.json"
  static let backtestPath = "/backtest"
  static let backtestFile = "backtest-v1.json"
  static let backtestAiPath = "/backtest/ai"
  static let backtestAiFile = "backtest-ai-v1.json"
  static let backtestRunPath = "/backtest/run"
  static let backtestRunFile = "backtest-run-v1.json"
  static let backtestTradesPath = "/backtest/trades"
  static let backtestTradesFile = "backtest-trades-v1.json"
  static let backtestDayPath = "/backtest/day"
  static let backtestDayFile = "backtest-day-v1.json"
  static let backtestStockPath = "/backtest/stock"
  static let backtestStockFile = "backtest-stock-v1.json"
  static let alertsPath = "/alerts"
  static let alertsFile = "alerts-v1.json"
  static let readinessPath = "/readiness"
  static let readinessFile = "readiness-v1.json"
  static let configPath = "/config"
  static let configFile = "config-v1.json"
  /// HTTP status codes, version and the JSON content type of an answer.
  static let ok = 200
  static let accepted = 202
  static let post = "POST"
  static let notFound = 404
  static let httpVersion = "HTTP/1.1"
  static let contentTypeHeader = "Content-Type"
  static let json = "application/json"

  /// The symbol of the position `withSecondPosition` adds.
  static let secondSymbol = "MNOP"
  /// The status document's fields it changes.
  static let statusField = "status"
  static let positionsField = "positions"
  static let symbolField = "symbol"
  /// The status fixture with its first position twice, the second under `secondSymbol`; unchanged
  /// when it holds none.
  static func withSecondPosition(_ data: Data) -> Data {
    guard var response = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      var status = response[statusField] as? [String: Any],
      let positions = status[positionsField] as? [[String: Any]], var second = positions.first else { return data }
    second[symbolField] = secondSymbol
    status[positionsField] = positions + [second]
    response[statusField] = status
    return (try? JSONSerialization.data(withJSONObject: response)) ?? data
  }

  /// A session whose every request is answered from the fixtures.
  static func session() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [FixtureProtocol.self]
    return URLSession(configuration: configuration)
  }

  /// The fixture for an API path, nil for a path the previews do not serve.
  static func file(for path: String) -> String? {
    switch path {
    case statusPath: return ProcessInfo.processInfo.environment[PreviewAPI.statusKey] ?? statusFile
    case settingsPath: return settingsFile
    case daysPath: return daysFile
    case barsPath: return barsFile
    case chartPath: return chartFile
    case pendingPath: return pendingFile
    case accountPath: return accountFile
    case decisionsPath: return decisionsFile
    case skippedPath: return skippedFile
    case performancePath: return performanceFile
    case flowPath: return flowFile
    case watchingPath: return watchingFile
    case symbolsPath: return symbolsFile
    case moversPath: return moversFile
    case jobsPath: return jobsFile
    case labReplayPath: return labReplayFile
    case tradeWhatIfPath: return tradeWhatIfFile
    case backtestPath: return backtestFile
    case backtestAiPath: return backtestAiFile
    case backtestRunPath: return backtestRunFile
    case backtestTradesPath: return backtestTradesFile
    case backtestDayPath: return backtestDayFile
    case backtestStockPath: return backtestStockFile
    case alertsPath: return alertsFile
    case readinessPath: return readinessFile
    case configPath: return configFile
    default:
      guard path.hasPrefix(daysPath + "/") else { return nil }
      return dayFiles[String(path.dropFirst(daysPath.count + 1))]
    }
  }

  override static func canInit(with request: URLRequest) -> Bool { true }
  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url else {
      client?.urlProtocol(self, didFailWithError: URLError(.badURL))
      return
    }
    var data = Self.file(for: url.path()).flatMap { try? Data(contentsOf: Self.folder.appendingPathComponent($0)) }
    if url.path() == Self.statusPath, ProcessInfo.processInfo.environment[PreviewAPI.secondPositionKey] != nil {
      data = data.map(Self.withSecondPosition)
    }
    // A run is asked for by a POST, which the bot accepts.
    let found = url.path() == Self.backtestRunPath && request.httpMethod == Self.post ? Self.accepted : Self.ok
    let code = data == nil ? Self.notFound : found
    if let response = HTTPURLResponse(url: url, statusCode: code, httpVersion: Self.httpVersion,
      headerFields: [Self.contentTypeHeader: Self.json]) {
      client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    }
    client?.urlProtocol(self, didLoad: data ?? Data())
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}
#endif
