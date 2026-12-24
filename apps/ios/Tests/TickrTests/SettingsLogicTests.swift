import CoreGraphics
import Foundation
import Synchronization
import Testing
@testable import Tickr
import TickrDesign
import TickrKit

/// The backup row of Settings → Jobs is green only when a good backup exists and no failure is
/// newer.
@MainActor
@Suite struct SettingsLogicTests {
  private static let earlier = "2026-11-16T13:00:00.000Z"
  private static let later = "2026-11-16T14:00:00.000Z"

  private func job(last: String?, failed: String?) throws -> BackupJobV1 {
    try decode(BackupJobV1.self, [
      "last_at": last ?? NSNull(),
      "last_failed_at": failed ?? NSNull(),
      "last_failed_error": failed == nil ? NSNull() : "disk full",
      "cause": NSNull(),
    ] as [String: Any])
  }

  @Test("The status row says connecting while the app reconnects by itself, then not reachable")
  func linkWords() throws {
    let reconnecting = try #require(BotLink.words(.reconnecting))
    #expect(reconnecting.text.key == L10n.Settings.connecting.key && reconnecting.tone == .warning)
    let lost = try #require(BotLink.words(.unreachable))
    #expect(lost.text.key == L10n.Settings.notReachable.key && lost.tone == .loss)
    let first = try #require(BotLink.words(.connecting))
    #expect(first.text.key == L10n.Settings.connecting.key && first.tone == .neutral)
    #expect(BotLink.words(.connected) == nil)
  }

  @Test func noBackupYetIsNeutral() throws {
    #expect(BackupRow.tone(try job(last: nil, failed: nil)) == .neutral)
  }

  @Test func goodBackupIsGreen() throws {
    #expect(BackupRow.tone(try job(last: Self.later, failed: Self.earlier)) == .profit)
    #expect(BackupRow.tone(try job(last: Self.later, failed: nil)) == .profit)
  }

  @Test func newerFailureIsRed() throws {
    #expect(BackupRow.tone(try job(last: Self.earlier, failed: Self.later)) == .loss)
    #expect(BackupRow.tone(try job(last: nil, failed: Self.later)) == .loss)
  }

  @Test func fixtureBackupIsGreen() throws {
    let jobs = try fixture(JobsV1.self, "jobs-v1.json")
    #expect(BackupRow.tone(jobs.backup) == .profit)
  }
}

/// The row that opens the morning check says what the check found.
@MainActor
@Suite struct MorningCheckRowTests {
  private func check(_ outcome: String, passed: [Bool]) throws -> MorningCheckV1 {
    try decode(MorningCheckV1.self, [
      "job": "preflight", "started_at": "2026-11-16T09:00:00.000Z", "finished_at": "2026-11-16T09:05:00.000Z",
      "day": "2026-11-16", "outcome": outcome, "blocks_start": false, "cause": NSNull(),
      "checks": passed.enumerated().map {
        ["name": "check\($0.offset)", "passed": $0.element, "cause": NSNull()] as [String: Any]
      },
    ] as [String: Any])
  }

  @Test func saysHowManyChecksFail() throws {
    #expect(MorningCheckSection.summary(try check("ready", passed: [true, true])) == L10n.Settings.allPassed)
    #expect(MorningCheckSection.summary(try check("failed", passed: [true, false])) == L10n.Settings.failing(1))
  }

  @Test("An outcome no check explains is said in words, never as passed")
  func outcomeWithoutAFailedCheck() throws {
    #expect(MorningCheckSection.summary(try check("no-session", passed: [])) == SystemText.noSession)
    #expect(MorningCheckSection.result(try check("failed", passed: [true])) != nil)
  }
}

/// Settings' reads go on while one of its screens is pushed over another, and end with the last.
@MainActor
@Suite struct SettingsScreensTests {
  @Test func aPushKeepsSettingsRead() {
    let app = AppModel()
    app.settingsScreen(shown: true)
    app.settingsScreen(shown: true)
    app.settingsScreen(shown: false)
    #expect(app.readsSettings)
    app.settingsScreen(shown: false)
    #expect(!app.readsSettings)
  }

  @Test("Without a bot's address no recorded days are read, which is not a bot with none")
  func noBotHasNoDays() async throws {
    let app = AppModel()
    app.connection = Connection()
    #expect(!app.isConfigured)
    let days = try await app.recordedDays()
    #expect(days == nil)
  }
}

/// The session bar's times: each under its place on the bar, inside the width, and a time that
/// would touch the one before it goes down a line.
@MainActor
@Suite struct SessionTimeMarksTests {
  /// The day's four times at 04:00, 09:30, 16:00 and 20:00 on a 04:00 to 20:00 bar.
  let shares = [0, 5.5 / 16, 12.0 / 16, 1]

  @Test("Small labels fit on one line, each centred under its share and kept inside the width")
  func oneLine() {
    let sizes = Array(repeating: CGSize(width: 40, height: 14), count: 4)
    let places = SessionTimeMarks.placements(width: 320, sizes: sizes, shares: shares)
    #expect(places.map(\.line) == [0, 0, 0, 0])
    #expect(places[0].x == 0)
    let regularOpen: CGFloat = 320 * 5.5 / 16 - 20
    #expect(places[1].x == regularOpen)
    // Typed: inside #expect a bare `320 - 40` is decomposed as an Int and never equals a CGFloat.
    let trailing: CGFloat = 320 - 40
    #expect(places[3].x == trailing)
    #expect(SessionTimeMarks.height(places, sizes: sizes) == 14)
  }

  @Test("At large sizes 09:30 would touch 04:00, so it goes to the second line, and the height counts both")
  func secondLine() {
    // 04:00 ends at 100; 09:30, centred at 110, starts at 60.
    let sizes = Array(repeating: CGSize(width: 100, height: 40), count: 4)
    let places = SessionTimeMarks.placements(width: 320, sizes: sizes, shares: shares)
    #expect(places.map(\.line) == [0, 1, 0, 1])
    let twoLines: CGFloat = 40 * 2 + SessionTimeMarks.gap
    #expect(SessionTimeMarks.height(places, sizes: sizes) == twoLines)
  }

  @Test("The last label ends at the trailing edge, never past it")
  func insideTrailingEdge() {
    let sizes = [CGSize(width: 30, height: 14), CGSize(width: 60, height: 14)]
    let places = SessionTimeMarks.placements(width: 200, sizes: sizes, shares: [0, 1])
    let edge: CGFloat = 200
    #expect(places[1].x + 60 == edge)
  }
}

/// Holds a test server's answers back until the test lets them go: a slow server by the test's word,
/// not by a clock that a busy machine outruns. A held answer waits also after its read was cancelled,
/// as a real server's would.
final class AnswerGate: Sendable {
  private struct State {
    var held = true
    var waiting: [CheckedContinuation<Void, Never>] = []
  }

  private let state = Mutex(State())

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

/// Answers GET /broker-accounts with the document and HTTP status the test sets; answers of
/// `slowHost` come only once `gate` lets them go, as a server that is slow to answer.
struct BrokerAccountsStub: APITransport {
  let gate: AnswerGate
  static let answer = Mutex((status: okStatus, body: Data()))
  static let okStatus = 200
  static let slowHost = "old.test"

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    if url.host() == Self.slowHost { await gate.pass() }
    let (status, body) = Self.answer.withLock { ($0.status, $0.body) }
    let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (body, response)
  }
}

/// The iPhone and iPad model's read of the broker key's accounts (GET /broker-accounts).
@MainActor
@Suite(.container, .serialized) struct BrokerAccountsModelTests {
  static let address = URL(string: "http://broker.test")!
  static let otherAddress = URL(string: "http://\(BrokerAccountsStub.slowHost)")!
  static let forbidden = 403
  static let notFound = 404
  private let gate = AnswerGate()

  init() {
    Container.shared.apiClient.register { [gate] endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: BrokerAccountsStub(gate: gate))
    }
  }

  /// A model pointed at `address`, made after the stub is in place.
  func model(at address: URL = Self.address) -> AppModel {
    let model = AppModel()
    model.connection = Connection(address: address)
    return model
  }

  func answer(_ status: Int, _ body: Data) {
    BrokerAccountsStub.answer.withLock { $0 = (status, body) }
  }

  /// The error-v1 fixture with `error` set to `code`.
  func refusal(_ code: String) throws -> Data {
    var object = try fixtureObject("error-v1.json")
    object["error"] = code
    return try JSONSerialization.data(withJSONObject: object)
  }

  @Test("A failed read clears the list and says why; a bot without the route says nothing")
  func failedReadClears() async throws {
    let model = model()
    answer(BrokerAccountsStub.okStatus, try Data(contentsOf: fixturesDir.appending(path: "broker-accounts-v1.json")))
    await model.refreshBrokerAccounts()
    #expect(model.brokerAccounts != nil && model.brokerAccountsError == nil)
    answer(Self.forbidden, try Data(contentsOf: fixturesDir.appending(path: "error-v1.json")))
    await model.refreshBrokerAccounts()
    #expect(model.brokerAccounts == nil, "a failed read never shows the older list as current")
    #expect(model.brokerAccountsError != nil && model.showsBroker, "the card says the read failed")
    answer(Self.notFound, try refusal("not_found"))
    await model.refreshBrokerAccounts()
    #expect(model.brokerAccounts == nil && !model.showsBroker, "an older bot has no card and no row at all")
  }

  @Test("A late list from the address before a switch never shows as the new address's")
  func lateListIsDropped() async throws {
    let model = model(at: Self.otherAddress)
    answer(BrokerAccountsStub.okStatus, try Data(contentsOf: fixturesDir.appending(path: "broker-accounts-v1.json")))
    let late = Task { await model.refreshBrokerAccounts() }
    await gate.reached()
    model.connection = Connection(address: Self.address)
    gate.release()
    await late.value
    #expect(model.brokerAccounts == nil, "the old address's list replaced the new one's")
  }
}
