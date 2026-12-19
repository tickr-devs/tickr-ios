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

  @Test func noBackupYetIsNeutral() throws {
    #expect(JobsSection.backupTone(try job(last: nil, failed: nil)) == .neutral)
  }

  @Test func goodBackupIsGreen() throws {
    #expect(JobsSection.backupTone(try job(last: Self.later, failed: Self.earlier)) == .profit)
    #expect(JobsSection.backupTone(try job(last: Self.later, failed: nil)) == .profit)
  }

  @Test func newerFailureIsRed() throws {
    #expect(JobsSection.backupTone(try job(last: Self.earlier, failed: Self.later)) == .loss)
    #expect(JobsSection.backupTone(try job(last: nil, failed: Self.later)) == .loss)
  }

  @Test func fixtureBackupIsGreen() throws {
    let jobs = try fixture(JobsV1.self, "jobs-v1.json")
    #expect(JobsSection.backupTone(jobs.backup) == .profit)
  }
}

/// Answers GET /broker-accounts with the document and HTTP status the test sets; answers of
/// `slowHost` come only after `slowSeconds`, as a server that is slow to answer.
struct BrokerAccountsStub: APITransport {
  static let answer = Mutex((status: okStatus, body: Data()))
  static let okStatus = 200
  static let slowHost = "old.test"
  static let slowSeconds = 0.4

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    if url.host() == Self.slowHost { try await Task.sleep(for: .seconds(Self.slowSeconds)) }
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

  init() {
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: BrokerAccountsStub())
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
    #expect(model.brokerAccountsError != nil, "the card says the read failed")
    answer(Self.notFound, try refusal("not_found"))
    await model.refreshBrokerAccounts()
    #expect(model.brokerAccounts == nil && model.brokerAccountsError == nil, "an older bot has no card at all")
  }

  @Test("A late list from the address before a switch never shows as the new address's")
  func lateListIsDropped() async throws {
    let model = model(at: Self.otherAddress)
    answer(BrokerAccountsStub.okStatus, try Data(contentsOf: fixturesDir.appending(path: "broker-accounts-v1.json")))
    let late = Task { await model.refreshBrokerAccounts() }
    try await Task.sleep(for: .seconds(BrokerAccountsStub.slowSeconds / 2))
    model.connection = Connection(address: Self.address)
    await late.value
    #expect(model.brokerAccounts == nil, "the old address's list replaced the new one's")
  }
}
