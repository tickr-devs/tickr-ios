import Foundation
import Synchronization
import Testing
@testable import Tickr
import TickrKit

/// A picked past day on Activity shows only its own trades.
@MainActor
@Suite struct ActivityDayTests {
  @Test func theAskedDaysDocumentLoads() throws {
    let day = try fixture(DayV1.self, "day-v1.json")
    #expect(ActivityModel.phase(of: day, asked: day.day) == .loaded)
  }

  @Test func anotherDaysDocumentIsRefusedWithBothDays() throws {
    let day = try fixture(DayV1.self, "day-v1.empty.json")
    let asked = try WireDate("2026-11-16")
    guard case .failed(let cause) = ActivityModel.phase(of: day, asked: asked) else {
      Issue.record("another day's document loaded")
      return
    }
    #expect(cause.contains(asked.text))
    #expect(cause.contains(day.day.text))
  }
}

/// One shown day for every tab (Home stepped to yesterday while every
/// other tab stayed on today).
@MainActor
@Suite struct SharedDayTests {
  @Test func todayIsShownUntilADayIsPicked() {
    let app = AppModel()
    #expect(app.isLive)
    #expect(app.shownDay == app.today)
  }

  @Test func aPickedDayIsTheShownDayAndItsPartsStartEmpty() throws {
    let app = AppModel()
    let past = try WireDate("2026-11-13")
    app.selectedDay = past
    #expect(!app.isLive)
    #expect(app.shownDay == past)
    // Nothing of the day shown before stays under the new one.
    #expect(app.flow == nil && app.symbols == nil && app.movers == nil && app.skipped == nil)
    #expect(app.flowPending)
    app.selectedDay = nil
    #expect(app.isLive)
  }

  /// A tap on Home's ticker opens Activity on today at the event, asks once to bring its line
  /// into view, and another tab ends the mark.
  @Test func aTickerTapOpensActivityOnToday() throws {
    let app = AppModel()
    app.selectedDay = try WireDate("2026-11-13")
    let event = Board.Event(id: "trade-0-enter", time: Date(), tag: "", text: "ABCD", tone: .teal)
    app.showInActivity(event)
    #expect(app.selectedDay == nil && app.selectedTab == .activity)
    #expect(app.journalFocus == event && app.journalReveal)
    app.journalRevealed()
    #expect(app.journalFocus == event && !app.journalReveal)
    app.selectedTab = .home
    #expect(app.journalFocus == nil && !app.journalReveal)
  }

  /// "22 blocked by 5 rules" opens the Lab at its count, on the day shown, and asks once; leaving
  /// the Lab before the count is read ends the request.
  @Test func theBlockedCountOpensTheLab() throws {
    let app = AppModel()
    let past = try WireDate("2026-11-13")
    app.selectedDay = past
    app.showRefusals()
    #expect(app.selectedDay == past && app.selectedTab == .lab && app.refusalsReveal)
    app.refusalsRevealed()
    #expect(!app.refusalsReveal)
    app.showRefusals()
    app.selectedTab = .activity
    #expect(!app.refusalsReveal)
  }

  /// Over a weekend's status Activity lists the last session: its count opens on that session.
  @Test func theBlockedCountOfARestingDayOpensOnThatDay() throws {
    let app = AppModel()
    let friday = try WireDate("2026-11-13")
    #expect(app.selectedDay == nil)
    app.showRefusals(resting: friday)
    #expect(app.selectedDay == friday && app.selectedTab == .lab && app.refusalsReveal)
  }

  /// A recorded day has no Positions tab and no live price: what is open or quoted now is today's.
  @Test func aRecordedDayHasNoPositions() throws {
    #expect(AppTab.shown(live: true) == AppTab.ordered)
    #expect(!AppTab.shown(live: false).contains(.positions))
    let app = AppModel()
    app.selectedTab = .positions
    app.selectedDay = try WireDate("2026-11-13")
    #expect(app.selectedTab == .home && !app.isLive)
    #expect(app.livePrice("ABCD") == nil)
    // A link to the open positions opens today.
    app.selectedTab = .positions
    #expect(app.selectedDay == nil && app.selectedTab == .positions)
  }

  /// Activity offers only the panes the bot recorded something for.
  @Test func activityLeavesOutWhatWasNotRecorded() throws {
    let day = { (parts: String) throws -> DaySummary in
      let json = """
        {"day": "2026-11-13", "trades": 0, "wins": 0, "losses": 0, "result_gross_usd": "0", "has_bars": false,
         "result_net_usd": null, "parts": \(parts), "clean": {"verdict": "clean", "cause": null, "causes": [],
         "reconcile_rows": 1, "first_reconcile_at": null, "last_reconcile_at": null, "day_end_seq": 1}}
        """
      return try Wire.decoder().decode(DaySummary.self, from: Data(json.utf8))
    }
    #expect(ActivityView.Pane.shown(of: nil) == [.trades, .skipped, .journal])
    #expect(ActivityView.Pane.shown(of: try day("null")) == [.trades, .skipped, .journal])
    #expect(ActivityView.Pane.shown(of: try day(#"["events"]"#)) == [.trades, .journal])
    #expect(ActivityView.Pane.shown(of: try day("[]")) == [.trades])
  }
}

/// The Lab's active strategy follows the shown day: a recorded day's figures come from its own
/// record, never from the status's session.
@Suite struct LabActiveDayTests {
  @Test func aRecordedDayIsDrawnFromItsRecord() throws {
    let status = try fixture(StatusV1.self, "status-v1.example.json")
    let day = try fixture(DayV1.self, "day-v1.json")
    let active = ActiveDay(status: status, past: day, open: ["ABCD": 1])
    #expect(active.recordedDay == day.day)
    #expect(active.total == day.resultUsd.value)
    #expect(active.open == 0)
    #expect(active.closes.count == day.trades.count)
    // The versions its own trades name, each once; never the status's in their place.
    let traded = Set(day.trades.compactMap(\.strategy).map { [$0.name, $0.version] })
    #expect(Set(active.strategies.map { [$0.name, $0.version] }) == traded)
    #expect(active.strategies.count == traded.count)
  }

  @Test func theLiveSessionIsDrawnFromTheStatus() throws {
    let status = try fixture(StatusV1.self, "status-v1.example.json")
    let active = ActiveDay(status: status, past: nil, open: [:])
    #expect(active.recordedDay == nil)
    // No current price for an open position: no result yet ("—"), never the closed trades alone.
    #expect(active.total == nil)
    // ABCD open at +16.10 on top of the closed trades' -1.67.
    let marked = ActiveDay(status: status, past: nil, open: ["ABCD": Decimal(string: "16.10")!])
    #expect(marked.total == Decimal(string: "14.43"))
    #expect(active.open == status.positions.count)
    #expect(active.strategies == [status.strategy])
  }
}

/// The test target takes no FactoryTesting (the app already carries FactoryKit through TickrKit):
/// this is its `.container` trait, a fresh container and fresh singletons for each test.
nonisolated struct FreshContainer: SuiteTrait, TestTrait, TestScoping {
  let isRecursive = true

  @concurrent func provideScope(
    for test: Test, testCase: Test.Case?, performing function: @concurrent @Sendable () async throws -> Void
  ) async throws {
    try await Scope.$singleton.withValue(Scope.singleton.clone()) {
      try await Container.$shared.withValue(Container()) {
        try await function()
      }
    }
  }
}

extension Trait where Self == FreshContainer {
  static var container: FreshContainer { FreshContainer() }
}

/// Answers every request with the document the test sets (here GET /days).
final class DaysStub: URLProtocol {
  static let body = Mutex(Data())

  static func session() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [DaysStub.self]
    return URLSession(configuration: configuration)
  }

  override static func canInit(with request: URLRequest) -> Bool { true }
  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    guard let url = request.url,
      let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
        headerFields: ["Content-Type": "application/json"]) else { return }
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Self.body.withLock { $0 })
    client?.urlProtocolDidFinishLoading(self)
  }

  override func stopLoading() {}
}

/// Activity over a weekend: a status of a day the bot's calendar marks closed gives way to the
/// last recorded session; a status of a trading day, or of today, stands.
@MainActor
@Suite(.container, .serialized) struct LastSessionTests {
  static let address = URL(string: "http://days.test")!

  /// An ActivityModel that read Sunday 2026-12-13 (no session) and Friday 2026-12-11 (regular)
  /// from GET /days, with the bot's clock at noon in New York on `today`.
  func activity(today: String) async throws -> ActivityModel {
    var document = try fixtureObject("days-v1.json")
    let template = try #require((document["days"] as? [[String: Any]])?.first)
    document["days"] = [("2026-12-13", "none"), ("2026-12-11", "regular")].map { day, session in
      var row = template
      row["day"] = day
      row["session"] = session
      return row
    }
    let body = try JSONSerialization.data(withJSONObject: document)
    DaysStub.body.withLock { $0 = body }
    Container.shared.urlSession.register { DaysStub.session() }
    let noon = try WireDate(today).noonInNewYork
    Container.shared.now.register { { noon } }
    // The app host made its own AppModel on the real clock: this test's reads the pinned one.
    Container.shared.appModel.register { AppModel() }
    let activity = ActivityModel()
    await activity.loadDays(Self.address)
    #expect(activity.days.map(\.day.text) == ["2026-12-13", "2026-12-11"])
    #expect(activity.today.text == today)
    return activity
  }

  /// The status fixture as written at noon in New York (17:00 UTC in December) on `day`.
  func status(writtenOn day: String) throws -> StatusV1 {
    var object = try fixtureObject("status-v1.example.json")
    object["written_at"] = "\(day)T17:00:00.000Z"
    return try decode(StatusV1.self, object)
  }

  @Test("A Sunday status on Monday gives way to Friday's session")
  func closedDayGivesWay() async throws {
    let activity = try await activity(today: "2026-12-14")
    #expect(activity.lastSession(insteadOf: try status(writtenOn: "2026-12-13"))?.text == "2026-12-11")
  }

  @Test("A status of a trading day stands")
  func tradingDayStands() async throws {
    let activity = try await activity(today: "2026-12-14")
    #expect(activity.lastSession(insteadOf: try status(writtenOn: "2026-12-11")) == nil)
  }

  @Test("Today's status stands, even on a closed day")
  func todayStands() async throws {
    let activity = try await activity(today: "2026-12-13")
    #expect(activity.lastSession(insteadOf: try status(writtenOn: "2026-12-13")) == nil)
  }
}
