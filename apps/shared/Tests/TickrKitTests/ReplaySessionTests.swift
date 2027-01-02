import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// Answers a replay's three reads from the contract's fixtures; a path missing here is refused.
private final class ReplayRoutes: APITransport {
  static let day = "/days/2026-11-16"
  let answers: Mutex<[String: Data]>

  init(bars: Data? = nil, events: String = "day-events-v1.json") throws {
    answers = Mutex([
      "/bars": try bars ?? fixture("bars-v1.json"), Self.day: try fixture("day-v1.json"), "/events": try fixture(events)
    ])
  }

  func remove(_ path: String) { answers.withLock { $0[path] = nil } }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let body = answers.withLock { $0[url.path()] }
    let response = try #require(HTTPURLResponse(
      url: url, statusCode: body == nil ? 503 : 200, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (try body ?? fixture("error-v1.json"), response)
  }
}

/// A clock whose sleeps end at once, each `late` after its time: as if the app had stood in the
/// background for so long.
private final class QuickClock: Clock {
  let time = Mutex(ContinuousClock.now)
  let late: Duration

  init(late: Duration = .zero) { self.late = late }

  var now: ContinuousClock.Instant { time.withLock { $0 } }
  var minimumResolution: Duration { .zero }

  func sleep(until deadline: ContinuousClock.Instant, tolerance: Duration?) async throws {
    try Task.checkCancellation()
    time.withLock { $0 = deadline.advanced(by: late) }
  }
}

@MainActor
@Suite("A day's replay, read from the bot")
struct ReplaySessionTests {
  static let symbol = "ABCD"
  let day: WireDate
  let session = ReplaySession()

  init() throws { day = try WireDate("2026-11-16") }

  private func client(_ routes: ReplayRoutes) throws -> APIClient {
    APIClient(baseURL: try #require(URL(string: "http://replay.test")), transport: routes)
  }

  @Test("The day is read, then plays; every new minute draws the chart, Done ends it")
  func opens() async throws {
    var drawn = 0
    session.drawn = { drawn += 1 }
    await session.open(Self.symbol, day: day, from: try client(ReplayRoutes()))
    #expect(session.phase == .open && session.isOpen)
    #expect(session.record?.barSymbols.contains(Self.symbol) == true)
    // The bot bought after the last captured candle, so it opens on all of them.
    #expect(session.frame?.bars.count == 3)
    #expect(session.slots(.m1) == 3 && session.slots(.m5) == 1)
    let before = drawn
    session.player?.step(-1)
    #expect(drawn == before + 1 && session.frame?.bars.count == 2)
    session.close()
    #expect(!session.isOpen && session.frame == nil && session.slots(.m1) == nil)
  }

  @Test("Without the day's events nothing plays: the stop would stand where it no longer was")
  func refusesWithoutEvents() async throws {
    let routes = try ReplayRoutes()
    routes.remove("/events")
    await session.open(Self.symbol, day: day, from: try client(routes))
    guard case .failed = session.phase else {
      Issue.record("played without events")
      return
    }
    #expect(session.frame == nil)
  }

  @Test("A journal the bot could not read plays nothing and shows none of the bot's technical words")
  func refusesUnreadJournal() async throws {
    await session.open(Self.symbol, day: day, from: try client(ReplayRoutes(events: "day-events-v1.empty.json")))
    #expect(session.phase == .failed(nil))
  }

  @Test("It moves on only while it plays, at its speed")
  func pace() async throws {
    // A day that opens before its end: at the end nothing is left to play.
    await session.open(Self.symbol, day: day, from: try client(ReplayRoutes(bars: bars(20))))
    #expect(session.pace == ReplayPlayer.openingSpeed)
    session.player?.toggle()
    #expect(session.pace == 0)
  }

  /// The fixture's first candle in each of `minutes` minutes.
  private func bars(_ minutes: Int) throws -> Data {
    var document = try #require(try JSONSerialization.jsonObject(with: fixture("bars-v1.json")) as? [String: Any])
    let first = try #require((document["bars"] as? [[String: Any]])?.first)
    document["bars"] = (0..<minutes).map { minute in
      first.merging(["start": String(format: "2026-11-16T15:%02d:00.000Z", minute)]) { $1 }
    }
    return try JSONSerialization.data(withJSONObject: document)
  }

  /// The minutes each wake moved the day on by, playing `minutes` minutes from the first one.
  private func played(_ minutes: Int, on clock: QuickClock) async throws -> [Double] {
    await session.open(Self.symbol, day: day, from: try client(ReplayRoutes(bars: bars(minutes))))
    session.player?.seek(0)
    session.player?.toggle()
    var moments = [try #require(session.player?.moment)]
    session.drawn = { if let moment = self.session.player?.moment { moments.append(moment) } }
    await session.run(on: clock)
    return zip(moments.dropFirst(), moments).map { $0.timeIntervalSince($1) / ChartReplay.minute }
  }

  @Test("Playing moves the day on minute by minute and stops at its end")
  func playsToTheEnd() async throws {
    let steps = try await played(20, on: QuickClock())
    #expect(steps.count > 1 && steps.allSatisfy { $0 == 1 })
    #expect(session.player?.atEnd == true && session.pace == 0)
  }

  @Test("The time the app stood in the background is not played")
  func backgroundIsNotPlayed() async throws {
    let steps = try await played(20, on: QuickClock(late: .seconds(3_600)))
    #expect(steps.count > 1 && steps.allSatisfy { $0 <= ReplaySession.mostSteps })
    #expect(session.player?.atEnd == true)
  }

  @Test("Paused, the clock moves nothing")
  func pausedStands() async throws {
    await session.open(Self.symbol, day: day, from: try client(ReplayRoutes(bars: bars(20))))
    session.player?.seek(0)
    let moment = try #require(session.player?.moment)
    await session.run(on: QuickClock())
    #expect(session.player?.moment == moment && session.pace == 0)
  }

  @Test("Only finished recorded trading days can be replayed, newest first")
  func days() throws {
    let listed = try Wire.decoder().decode(DaysV1.self, from: fixture("days-v1.json")).days
    let newest = try #require(listed.map(\.day).max())
    let days = ReplaySession.days(listed, today: newest)
    #expect(days.allSatisfy { $0.day < newest && $0.hasBars && $0.session != .closed })
    #expect(days.map(\.day) == days.map(\.day).sorted(by: >))
    #expect(ReplaySession.days(listed, today: nil).isEmpty)
  }
}
