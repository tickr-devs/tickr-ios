import FactoryTesting
import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// Answers every read with one status document and counts the reads of /status.
private final class StatusAnswer: APITransport {
  private let body: Data
  private let reads = Mutex(0)

  init(_ body: Data) {
    self.body = body
  }

  var read: Bool { reads.withLock { $0 } > 0 }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    if url.path().hasSuffix(APIClient.statusPath) { reads.withLock { $0 += 1 } }
    return (body, try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)))
  }
}

/// While the tour shows the demo day, the bot's own alarm still ends it.
@MainActor
@Suite(.container) struct TourWatchTests {
  private let bot = APIClient.Endpoint(baseURL: BotAddress.url, token: "t")
  /// How often, and how long apart, the test looks for the first read.
  static let tries = 100
  static let pauseMilliseconds = 20

  private func tour() throws -> Tour {
    let name = "TourWatchTests"
    let defaults = try #require(UserDefaults(suiteName: name))
    defaults.removePersistentDomain(forName: name)
    return Tour(enabled: true, defaults: defaults)
  }

  /// Watches a bot answering `fixtureName` until its status was read once and `done` holds for the
  /// tour (or the tries run out), then ends the watch.
  private func watching(_ fixtureName: String, until done: (Tour) -> Bool = { _ in true }) async throws
    -> (Tour, StatusAnswer) {
    let answer = StatusAnswer(try fixture(fixtureName))
    Container.shared.apiClient.register { endpoint in APIClient(baseURL: endpoint.baseURL, transport: answer) }
    let tour = try tour()
    tour.replay()
    let watch = Task { await TourWatch.watch(bot, tour: tour) }
    for _ in 0..<Self.tries where !answer.read || !done(tour) {
      try await Task.sleep(for: .milliseconds(Self.pauseMilliseconds))
    }
    // The read's answer reaches the tour on the main actor after it.
    try await Task.sleep(for: .milliseconds(Self.pauseMilliseconds))
    watch.cancel()
    _ = await watch.value
    return (tour, answer)
  }

  @Test func theBotsAlarmEndsTheTourWithoutCountingItSeen() async throws {
    let (tour, answer) = try await watching("status-response-v1.stale.json") { !$0.running }
    #expect(answer.read)
    #expect(!tour.running && !tour.seen)
    // The hold goes with the watch: the tour can be played again.
    tour.replay()
    #expect(tour.running)
  }

  @Test func aCalmBotLeavesTheTourRunning() async throws {
    let (tour, answer) = try await watching("status-response-v1.minimal.json")
    #expect(answer.read)
    #expect(tour.running)
  }

  /// The weekend's status is stale while the bot is off by its schedule: calm on the screens, so
  /// the tour goes on; the same silence while the bot should run, or with a position, is an alarm.
  @Test func aBotOffByItsScheduleIsNoAlarm() throws {
    #expect(!TourWatch.alarms(try BotRunTests.response(), staleSeconds: BotRunTests.staleSeconds))
    #expect(!TourWatch.alarms(try BotRunTests.response(), staleSeconds: nil))
    #expect(TourWatch.alarms(try BotRunTests.response(expectedRunning: true), staleSeconds: BotRunTests.staleSeconds))
    #expect(TourWatch.alarms(try BotRunTests.response(flat: false), staleSeconds: BotRunTests.staleSeconds))
  }

  @Test func theDemoDayIsNeverWatched() async throws {
    let tour = try tour()
    tour.replay()
    await TourWatch.watch(APIClient.Endpoint(baseURL: DemoDay.address), tour: tour)
    await TourWatch.watch(nil, tour: tour)
    #expect(tour.running)
  }
}
