import Foundation
import Synchronization
import Testing
@testable import Tickr
import TickrDesign
import TickrKit
import TickrScreens

/// The "Demo day" switch on the phone: the address and the sign-in never change, requests go to
/// the demo day the app carries (never the network, no token), and off is the bot with the sign-in.
@MainActor
@Suite struct DemoDayTests {
  private let signedIn = Connection(signedIn: true)

  @Test func onTalksToTheDemoTheAppCarries() {
    let connection = signedIn.demo(true)
    #expect(connection.url == DemoDay.address)
    #expect(connection.address == BotAddress.url)
    #expect(connection.signedIn)
    // The sign-in never goes to the demo day: it is not the bot's address.
    #expect(!connection.endpoint(for: DemoDay.address).signedIn)
  }

  @Test func onWorksWithoutSigningIn() {
    // Never signed in: the sign-in is shown and nothing is read, but the demo day still has its address.
    #expect(Connection().url == nil && Connection().needsSignIn)
    #expect(Connection().demo(true).url == DemoDay.address)
    #expect(!Connection().demo(true).needsSignIn)
  }

  @Test func aGuestIsOneWithoutASignInWhateverTheDemoShows() throws {
    #expect(Connection().guest)
    #expect(Connection().demo(true).guest && Connection().touring(true).guest)
    #expect(!signedIn.guest && !signedIn.demo(true).guest)
    // A development address asks for no sign-in.
    let mac = try #require(URL(string: "http://127.0.0.1:8767"))
    #expect(!Connection(address: mac).guest && !Connection(address: mac, demo: true).guest)
  }

  @Test func withoutAnAccountNoBarSpeaksOfTheLink() {
    let app = AppModel()
    app.connection = Connection()
    #expect(app.connectionMessage == nil)
    #expect(LinkMessage.Said.of(app, alarms: true) == nil)
  }

  @Test func theSignInClosesSettings() {
    let app = AppModel()
    app.connection = Connection().demo(true)
    app.settingsShown = true
    app.connection = Connection().demo(true).demo(false)
    #expect(app.connection.needsSignIn && !app.settingsShown)
  }

  @Test func theDemoDayDoesNotHideThatAnAccountIsNeeded() throws {
    #expect(Connection().needsAccount && Connection().demo(true).needsAccount)
    let mac = try #require(URL(string: "http://127.0.0.1:8767"))
    #expect(!Connection(address: mac).needsAccount)
    #expect(!Connection(address: mac, simulatorToken: "token").needsAccount)
  }

  @Test func offIsTheBotWithItsSignIn() {
    let connection = signedIn.demo(true).demo(false)
    #expect(connection == signedIn)
    #expect(connection.url == BotAddress.url)
    #expect(connection.endpoint(for: BotAddress.url).signedIn)
  }

  @Test func theTourShowsTheDemoDayAndLeavesTheSwitchAlone() throws {
    let touring = signedIn.touring(true)
    #expect(touring.url == DemoDay.address && touring.showsDemo)
    #expect(!touring.demo && touring.signedIn && touring.address == BotAddress.url)
    #expect(!touring.endpoint(for: DemoDay.address).signedIn)
    // The sign-in follows the account while the tour runs, and the tour stays on.
    #expect(touring.signedIn(false).tour && touring.demo(true).tour)
    // After the tour the bot's own data is back.
    #expect(touring.touring(false) == signedIn)
    // Never saved: the next launch starts on the bot's own data.
    let defaults = try #require(UserDefaults(suiteName: "DemoDayTests.tour"))
    defaults.removePersistentDomain(forName: "DemoDayTests.tour")
    touring.save(defaults)
    #expect(!defaults.bool(forKey: Connection.demoKey))
  }

  @Test func theSignInNeverGoesToAnotherHost() throws {
    let elsewhere = try #require(URL(string: "https://elsewhere.example/demo/status"))
    #expect(!signedIn.endpoint(for: elsewhere).signedIn)
    // Over plain HTTP no token is ever sent to another machine, only to this one (the
    // Simulator reading the phone's listener on the Mac's loopback).
    let lan = try #require(URL(string: "http://192.168.1.5:8767/status"))
    let loopback = try #require(URL(string: "http://127.0.0.1:8767/status"))
    #expect(!Connection.carriesToken(lan))
    #expect(Connection.carriesToken(loopback))
  }

  @Test func theSimulatorsTokenGoesOnlyToItsAddress() throws {
    let mac = try #require(URL(string: "http://127.0.0.1:8767"))
    let simulator = Connection(address: mac, simulatorToken: "token")
    #expect(!simulator.needsSignIn)
    #expect(simulator.endpoint(for: mac.appending(path: "status")).token == "token")
    #expect(simulator.endpoint(for: BotAddress.url).token == nil)
  }

  @Test func aDevelopmentAddressNeedsNoSignInAndGetsNoToken() throws {
    let defaults = try #require(UserDefaults(suiteName: "DemoDayTests.address"))
    defaults.removePersistentDomain(forName: "DemoDayTests.address")
    let connection = Connection.load(defaults, arguments: [Connection.addressKey: "http://127.0.0.1:9000"])
    let url = try #require(connection.url)
    #expect(url.absoluteString == "http://127.0.0.1:9000")
    #expect(connection.endpoint(for: url).token == nil && !connection.endpoint(for: url).signedIn)
    // The address alone decides, whatever sign-in the Keychain keeps: the launch's push
    // registration (`PushRegistrar.launched`) gets this unsigned address and sends nothing.
    #expect(connection.url.map(connection.endpoint(for:))?.signedIn == false)
    defaults.removePersistentDomain(forName: "DemoDayTests.address")
  }

  /// The address an older app saved for its pairing is not a development address: the phone
  /// signs in with the bot, and the saved copy is gone.
  @Test func anAddressAnOlderAppSavedIsDropped() throws {
    let defaults = try #require(UserDefaults(suiteName: "DemoDayTests.saved"))
    defaults.removePersistentDomain(forName: "DemoDayTests.saved")
    defaults.set("https://bot.tickr.bot", forKey: Connection.addressKey)
    let connection = Connection.load(defaults, arguments: [:])
    #expect(connection.address == BotAddress.url)
    #expect(defaults.string(forKey: Connection.addressKey) == nil)
    defaults.removePersistentDomain(forName: "DemoDayTests.saved")
  }

  @Test func theSwitchIsSavedAndLoaded() throws {
    let defaults = try #require(UserDefaults(suiteName: "DemoDayTests"))
    defaults.removePersistentDomain(forName: "DemoDayTests")
    let development = [Connection.addressKey: "http://127.0.0.1:9000"]
    defaults.set(true, forKey: Connection.demoKey)
    #expect(Connection.load(defaults, arguments: development).demo)
    defaults.set(false, forKey: Connection.demoKey)
    #expect(!Connection.load(defaults, arguments: development).demo)
    defaults.removePersistentDomain(forName: "DemoDayTests")
  }

  /// The file `pair-simulator` leaves: the address and the token, both required.
  @Test func theSimulatorTokenFileNeedsBothFields() {
    let good = Data(#"{"address": "http://127.0.0.1:8767", "token": "abc"}"#.utf8)
    #expect(SimulatorToken.decode(good) == SimulatorToken(address: "http://127.0.0.1:8767", token: "abc"))
    #expect(SimulatorToken.decode(Data(#"{"address": "http://127.0.0.1:8767", "token": ""}"#.utf8)) == nil)
    #expect(SimulatorToken.decode(Data(#"{"token": "abc"}"#.utf8)) == nil)
    #expect(SimulatorToken.decode(Data("abc".utf8)) == nil)
  }
}

/// The Day chart's time axis when its candles and its times come from different days, as for a
/// moment when the tour swaps the bot's day for the demo day: the chart draws its own candles
/// and never a range that ends before it begins.
@MainActor
@Suite struct ChartDayChangeTests {
  /// The fixture's 5-minute candles of 2026-11-16, moved to `day`.
  private func series(on day: String) throws -> ChartSeries {
    var object = try fixtureObject("chart-v1.json")
    let bars = try #require(object["bars"] as? [[String: Any]])
    object["bars"] = bars.map { bar in
      var moved = bar
      moved["start"] = (bar["start"] as? String)?.replacingOccurrences(of: "2026-11-16", with: day)
      return moved
    }
    return ChartSeries(chart: try decode(ChartV1.self, object)).gapless()
  }

  /// The calendar's session of 2026-11-16 in New York: the rest of that day is reserved.
  private func today() throws -> SessionSpan {
    let json = """
      {"day": "2026-11-16", "regular_open": "2026-11-16T14:30:00.000Z",
       "last_entry_at": "2026-11-16T20:30:00.000Z", "flatten_at": "2026-11-16T20:50:00.000Z",
       "regular_close": "2026-11-16T21:00:00.000Z", "premarket_open": "2026-11-16T09:00:00.000Z",
       "extended_close": "2026-11-17T01:00:00.000Z"}
      """
    return SessionSpan(try Wire.decoder().decode(SessionTimesV1.self, from: Data(json.utf8)))
  }

  @Test func todaysAxisRunsToTheReservedEnd() throws {
    let day = try series(on: "2026-11-16")
    let times = ChartTimes(real: day, drawn: day, range: .oneDay, today: try today())
    let last = try #require(day.candles.last)
    let reserved = try #require(times.reservedEnd)
    #expect(reserved > last.end)
    #expect(CandleChart.timeDomain(day, times) == day.candles[0].start...reserved)
  }

  @Test func anotherDaysTimesNeverEndTheAxisBeforeItsCandles() throws {
    let earlier = try series(on: "2026-11-16")
    let times = ChartTimes(real: earlier, drawn: earlier, range: .oneDay, today: try today())
    let later = try series(on: "2026-11-20")
    let first = try #require(later.candles.first)
    let last = try #require(later.candles.last)
    #expect(try #require(times.reservedEnd) < first.start)
    #expect(CandleChart.timeDomain(later, times) == first.start...last.end)
  }

  /// A study pane's legend for a candle its lines do not reach (the studies of a cleared or
  /// shorter read beside the candles on screen) shows the names without values and never traps.
  @Test func paneLegendsOutsideTheirLinesShowNoValue() throws {
    let day = try series(on: "2026-11-16")
    let last = try #require(day.candles.indices.last)
    let empty = CandleStudies(candles: [])
    for pane in [CandleChart.Pane.macd, .stochastic, .rsi, .atr, .obv] {
      let items = CandleChart.paneLegend(pane, studies: empty, atr: [], at: last)
      #expect(!items.isEmpty)
      #expect(items.allSatisfy { $0.value == nil })
    }
    let full = CandleStudies(candles: day.candles)
    let rsi = CandleChart.paneLegend(.rsi, studies: full, atr: [], at: last)
    #expect(rsi.first?.value == full.rsi[last])
    let obv = CandleChart.paneLegend(.obv, studies: full, atr: [], at: last)
    let value = try #require(full.obv[last])
    #expect(obv.first?.value == value)
    #expect(obv.first?.format(value) == Volume.signedCompact(value))
    #expect(obv.first?.format(-200_000) == "\u{2212}200K")
  }

  /// A study pane says why it is empty only when none of its lines has a value on any candle.
  @Test func onlyAPaneWithoutALineIsEmpty() throws {
    // The recorded day over again, for more candles than the longest study needs (MACD).
    let day = try series(on: "2026-11-16").candles
    let needed = Studies.macdSlow + Studies.macdSignal
    let candles = (0..<needed).flatMap { _ in day }
    let last = try #require(candles.indices.last)
    let panes = [CandleChart.Pane.macd, .stochastic, .rsi, .atr, .obv]
    let none = CandleStudies(candles: [])
    let full = CandleStudies(candles: candles)
    let atr = [Double?](repeating: 1, count: candles.count)
    for pane in panes {
      #expect(CandleChart.nothingDrawn(CandleChart.paneLegend(pane, studies: none, atr: [], at: last)))
      #expect(!CandleChart.nothingDrawn(CandleChart.paneLegend(pane, studies: full, atr: atr, at: last)))
    }
    // One line of two is enough; a pane without lines is not waiting for one.
    let macd = try #require(CandleChart.paneLegend(.macd, studies: none, atr: [], at: last).first)
    let obv = try #require(CandleChart.paneLegend(.obv, studies: full, atr: atr, at: last).first)
    #expect(!CandleChart.nothingDrawn([macd, obv]))
    #expect(!CandleChart.nothingDrawn([]))
  }

  /// A study pane's scale holds its line: one value or equal values get a range around them,
  /// only an empty pane the unit range.
  @Test func flatPaneScaleHoldsItsValue() {
    #expect(CandleChart.paneDomain([]) == -1...1)
    for values in [[2.5], [2.5, 2.5], [-300_000, -300_000], [0, 0]] {
      let domain = CandleChart.paneDomain(values)
      #expect(domain.contains(values[0]))
      #expect(domain.lowerBound < values[0] && values[0] < domain.upperBound)
    }
    #expect(CandleChart.paneDomain([2.5]).upperBound < 3)
    #expect(CandleChart.paneDomain([1, 3]).lowerBound == 1)
  }

  /// Each study pane's × turns off its own pane only; the rest keep their order.
  @Test func closingAPaneTurnsOffOnlyIt() {
    var lines = CandleChart.Lines()
    lines.macd = true
    lines.rsi = true
    lines.obv = true
    #expect(lines.panes == [.macd, .rsi, .obv])
    lines.remove(.rsi)
    #expect(lines.panes == [.macd, .obv])
    lines.remove(.obv)
    lines.remove(.macd)
    #expect(lines.panes.isEmpty)
    #expect(lines.volume)
  }

  /// Compared symbols' lines take the place of the price's averages and bands; nothing else changes.
  @Test func comparisonHidesOnlyAveragesAndBands() {
    var lines = CandleChart.Lines()
    lines.slowEMA = true
    lines.movingAverages = true
    lines.bollinger = true
    lines.macd = true
    lines.rsi = true
    var expected = lines
    expected.vwap = false
    expected.fastEMA = false
    expected.slowEMA = false
    expected.movingAverages = false
    expected.bollinger = false
    #expect(lines.compared == expected && lines.compared.panes == [.macd, .rsi])
  }

  /// A phone's folded and unfolded charts read the same choices: the phone's own set until one is
  /// made, then what was chosen in either layout.
  @Test func linesAreKeptForBothLayouts() throws {
    let suite = "chart-lines-\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    ChartKeys.registerDefaults(phone: true, in: defaults)
    #expect(CandleChart.Lines(kept: defaults) == CandleChart.Lines())
    #expect(!defaults.bool(forKey: ChartKeys.rsi))
    // Chosen on the unfolded screen.
    defaults.set(true, forKey: ChartKeys.rsi)
    var lines = CandleChart.Lines(kept: defaults)
    #expect(lines.panes == [.rsi])
    // Chosen on the folded one.
    lines.vwap = false
    lines.kind = .bars
    lines.keep(in: defaults)
    #expect(!defaults.bool(forKey: ChartKeys.vwap))
    #expect(defaults.bool(forKey: ChartKeys.fastEMA))
    #expect(defaults.string(forKey: ChartKeys.style) == ChartKind.bars.rawValue)
    #expect(CandleChart.Lines(kept: defaults) == lines)
  }
}

/// The answers of one test's `ChartReadStub`: GET /chart reads get `answer`; reads of an older
/// page (with `before`) get `older` when set, after `beforeOlder` runs (a change made while that
/// read is in flight).
final class ChartAnswers: Sendable {
  static let okStatus = 200
  static let unavailable = 503
  /// The query item of an older page's read (GET /chart's `before`).
  static let olderQuery = "before="

  let answer = Mutex((status: okStatus, body: Data()))
  let older = Mutex<(status: Int, body: Data)?>(nil)
  let beforeOlder = Mutex<(@Sendable () async -> Void)?>(nil)
}

/// Answers every request from its test's own `ChartAnswers` (GET /chart for these tests).
struct ChartReadStub: APITransport {
  let answers: ChartAnswers

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    var given = answers.answer.withLock { $0 }
    if url.query?.contains(ChartAnswers.olderQuery) == true, let older = answers.older.withLock({ $0 }) {
      if let change = answers.beforeOlder.withLock({ $0 }) { await change() }
      given = older
    }
    let response = try #require(HTTPURLResponse(url: url, statusCode: given.status, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (given.body, response)
  }
}

/// Answers the status, the settings and the quotes with the contract's fixtures, all of one moment.
struct LiveBidStub: APITransport {
  /// The bid of `ABCD` in the quotes fixture, in dollars.
  static let bid = 12.5
  static let fixtures = ["status": "status-response-v1.json", "settings": "settings-v1.json",
    "quotes": "quotes-response-v1.json"]

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let fixture = Self.fixtures[url.lastPathComponent]
    let body = try fixture.map { try Data(contentsOf: fixturesDir.appending(path: $0)) } ?? Data()
    let status = fixture == nil ? ChartAnswers.unavailable : ChartAnswers.okStatus
    let response = try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (body, response)
  }
}

/// The Chart tab's period row: a period reads its own range and interval, a change drops what
/// was read for the period before, and the minutes chosen last stay for the minutes chip.
@MainActor
@Suite(.container, .serialized) struct ChartPeriodChoiceTests {
  static let address = URL(string: "http://chart.test")!
  static let symbol = "ABCD"
  /// A last close, in dollars.
  static let close = 10.5
  let answers = ChartAnswers()

  init() {
    let answers = answers
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: ChartReadStub(answers: answers))
    }
  }

  func answer(_ status: Int, _ fixture: String) throws {
    let body = try Data(contentsOf: fixturesDir.appending(path: fixture))
    answers.answer.withLock { $0 = (status, body) }
  }

  /// A model showing `symbol` that has read `period` with the stub's answer.
  func chart(after period: ChartPeriod) async -> ChartModel {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.choose(period: period)
    await chart.loadRange(Self.address)
    return chart
  }

  @Test("Week's failed read is not shown as Month's")
  func failureStaysWithItsPeriod() async throws {
    try answer(ChartAnswers.unavailable, "error-v1.json")
    let chart = await chart(after: .week)
    #expect(chart.rangeFailure != nil)
    chart.choose(period: .month)
    #expect(chart.range == .fiveYears && chart.timeframe == .mo1)
    #expect(chart.rangeFailure == nil, "Month showed Week's failure")
  }

  @Test("Week's candles are not drawn as Month's")
  func candlesStayWithTheirPeriod() async throws {
    try answer(ChartAnswers.okStatus, "chart-v1.json")
    let chart = await chart(after: .week)
    #expect(chart.rangeChart != nil)
    chart.choose(period: .month)
    #expect(chart.rangeChart == nil, "Month kept Week's candles")
  }

  @Test("Another symbol takes the last one's candles off at once, before its own are read")
  func candlesStayWithTheirSymbol() async throws {
    try answer(ChartAnswers.okStatus, "bars-v1.json")
    let chart = ChartModel()
    chart.selectedDay = try WireDate("2026-11-16")
    chart.symbol = Self.symbol
    await chart.reloadBars(Self.address)
    #expect(chart.series != nil && chart.holdsDayBars)
    chart.symbol = ChartOlderPagesTests.otherSymbol
    #expect(chart.series == nil && !chart.holdsDayBars, "one symbol's candles under another's name")
    try answer(ChartAnswers.unavailable, "error-v1.json")
    await chart.show(symbol: ChartOlderPagesTests.otherSymbol, from: Self.address)
    #expect(chart.series == nil && chart.barsFailure != nil)
    // The failure stands in the chart's place only: the next reload takes it off.
    #expect(chart.phase == .idle)
    try answer(ChartAnswers.okStatus, "bars-v1.json")
    await chart.show(symbol: Self.symbol, from: Self.address)
    #expect(chart.series != nil && chart.barsFailure == nil)
  }

  @Test("A price follows the market on today's day chart only, while the bot has no live bid")
  func liveOnlyWithAMovingPrice() {
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.selectedDay = Container.shared.appModel().today
    #expect(chart.followsLive)
    chart.choose(period: .week)
    #expect(!chart.followsLive, "a standing price was called live")
    #expect(chart.headerPrice(close: Self.close) == Self.close)
    chart.choose(period: .minutes(.m1))
    #expect(chart.followsLive)
    chart.selectedDay = nil
    #expect(!chart.followsLive)
  }

  @Test("The chart says Live only once a candle of today is drawn")
  func liveAfterTheFirstBar() async throws {
    let noted = try WireTime("2026-11-16T15:00:02.123Z").date
    Container.shared.now.register { { noted } }
    // The app's own model already runs in the test host, on the real clock.
    let app = AppModel()
    Container.shared.appModel.register { app }
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.choose(period: .minutes(.m5))
    chart.selectedDay = Container.shared.appModel().today
    #expect(chart.followsLive && !chart.barsAreLive, "Live over a chart without candles")
    try answer(ChartAnswers.okStatus, "chart-v1.json")
    await chart.reloadBars(Self.address)
    #expect(chart.drawnCandles != nil && chart.barsAreLive)
  }

  @Test("With a live bid the price stands at it and follows the market on every period of today")
  func liveBidOnEveryPeriod() async throws {
    let noted = try WireTime("2026-11-16T15:00:02.123Z").date
    Container.shared.now.register { { noted } }
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: LiveBidStub())
    }
    let app = AppModel()
    app.connection = Connection(address: Self.address)
    Container.shared.appModel.register { app }
    await app.refresh()
    await app.refreshQuotes()
    let chart = ChartModel()
    chart.symbol = Self.symbol
    chart.selectedDay = app.today
    for period in [ChartPeriod.day, .week, .month] {
      chart.choose(period: period)
      #expect(chart.livePrice == LiveBidStub.bid && chart.headerPrice(close: Self.close) == LiveBidStub.bid)
      #expect(chart.followsLive)
    }
    chart.selectedDay = nil
    #expect(chart.livePrice == nil && chart.headerPrice(close: Self.close) == Self.close)
  }

  @Test("The minutes chosen last stay through the longer periods")
  func minutesStay() {
    let chart = ChartModel()
    chart.choose(period: .minutes(.m1))
    chart.choose(period: .day)
    #expect(chart.minutes == .m1 && chart.period == .day)
    chart.choose(period: .minutes(.h1))
    #expect(chart.minutes == .h1 && chart.range == .oneDay && chart.timeframe == .h1)
  }
}

/// Older pages of a chart beyond one day, read while scrolling back: joined in front of the shown
/// candles, kept under a fresh newest page, and a failed, foreign or outdated answer changes
/// nothing.
@MainActor
@Suite(.container, .serialized) struct ChartOlderPagesTests {
  static let address = URL(string: "http://chart.test")!
  static let newestStarts = ["2025-01-06T05:00:00.000Z", "2025-01-13T05:00:00.000Z"]
  static let olderStarts = ["2024-12-23T05:00:00.000Z", "2024-12-30T05:00:00.000Z"]
  static let newestNext = "2025-01-06"
  static let movedNext = "2025-01-13"
  static let otherSymbol = "WXYZ"
  let answers = ChartAnswers()

  init() {
    let answers = answers
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: ChartReadStub(answers: answers))
    }
  }

  /// A weekly five-year chart-v1 page of `symbol`.
  static func page(_ starts: [String], before: String?, next: String?, symbol: String = "ABCD") -> Data {
    let bars = starts.map { start in
      """
      {"start": "\(start)", "open": "10", "high": "11", "low": "9", "close": "10.5", "volume": "100",
       "extended": false}
      """
    }
    let quoted = { (date: String?) in date.map { "\"\($0)\"" } ?? "null" }
    return Data("""
      {"symbol": "\(symbol)", "interval": "1w", "range": "5y", "source": "massive", "cached_at": null,
       "cause": null, "bars": [\(bars.joined(separator: ","))], "before": \(quoted(before)),
       "next_before": \(quoted(next)), "api_version": 1}
      """.utf8)
  }

  /// A model showing ABCD by the week, its newest page read (it pages back from `newestNext`).
  func weekly() async -> ChartModel {
    answers.answer.withLock {
      $0 = (ChartAnswers.okStatus, Self.page(Self.newestStarts, before: nil, next: Self.newestNext))
    }
    let chart = ChartModel()
    chart.symbol = ChartPeriodChoiceTests.symbol
    chart.choose(period: .week)
    await chart.loadRange(Self.address)
    return chart
  }

  /// The older page that follows `weekly()`'s, of `symbol`.
  func answerOlder(symbol: String = ChartPeriodChoiceTests.symbol) {
    answers.older.withLock {
      $0 = (ChartAnswers.okStatus, Self.page(Self.olderStarts, before: Self.newestNext, next: nil, symbol: symbol))
    }
  }

  @Test("The older page goes in front, the paging ends with it, and a fresh newest page keeps it")
  func olderPageJoins() async throws {
    let chart = await weekly()
    #expect(chart.hasOlder)
    answerOlder()
    await chart.loadOlder(Self.address)
    let joined = try #require(chart.rangeChart)
    #expect(joined.bars.count == Self.olderStarts.count + Self.newestStarts.count)
    #expect(joined.nextBefore == nil)
    #expect(!chart.hasOlder)
    await chart.loadRange(Self.address)
    #expect(chart.rangeChart == joined, "a fresh newest page dropped the older candles")
  }

  @Test("A failed older read leaves the chart as it was")
  func failedReadChangesNothing() async throws {
    let chart = await weekly()
    let shown = chart.rangeChart
    let failure = try Data(contentsOf: fixturesDir.appending(path: "error-v1.json"))
    answers.older.withLock { $0 = (ChartAnswers.unavailable, failure) }
    await chart.loadOlder(Self.address)
    #expect(chart.rangeChart == shown)
    #expect(chart.hasOlder)
  }

  @Test("An older page of another symbol is dropped")
  func foreignPageDropped() async {
    let chart = await weekly()
    let shown = chart.rangeChart
    answerOlder(symbol: Self.otherSymbol)
    await chart.loadOlder(Self.address)
    #expect(chart.rangeChart == shown)
  }

  @Test("An older page read while another symbol was chosen is dropped")
  func choiceChangedDuringRead() async {
    let chart = await weekly()
    let shown = chart.rangeChart
    answerOlder()
    let other = Self.otherSymbol
    answers.beforeOlder.withLock { $0 = { await MainActor.run { chart.symbol = other } } }
    await chart.loadOlder(Self.address)
    #expect(chart.rangeChart == shown, "the older page joined under another symbol")
  }

  @Test("An older page whose before no longer matches the shown paging is dropped")
  func pagingMovedDuringRead() async throws {
    let chart = await weekly()
    answerOlder()
    // While the older read is in flight a fresh newest page moves the paging on.
    let answers = answers
    let moved = Self.page(Self.newestStarts, before: nil, next: Self.movedNext)
    let address = Self.address
    answers.beforeOlder.withLock {
      $0 = {
        answers.answer.withLock { $0 = (ChartAnswers.okStatus, moved) }
        await chart.loadRange(address)
      }
    }
    await chart.loadOlder(Self.address)
    let shown = try #require(chart.rangeChart)
    #expect(shown.bars.count == Self.newestStarts.count, "an outdated older page joined")
    #expect(shown.nextBefore == (try WireDate(Self.movedNext)))
  }

  @Test("A recorded day's range is the page that ends on it, and the latest one goes with today")
  func rangeOfARecordedDay() async throws {
    let chart = await weekly()
    chart.selectedDay = try WireDate("2025-01-05")
    #expect(chart.rangeChart == nil && chart.series == nil, "today's range stood under a recorded day")
    answerOlder()
    await chart.loadRange(Self.address)
    #expect(chart.rangeChart?.bars.count == Self.olderStarts.count)
    #expect(chart.series != nil)
  }

  @Test("A range read before the days are known stays when the chosen day turns out to be today")
  func rangeStaysWhenTheDayIsToday() async {
    let chart = await weekly()
    let read = chart.rangeChart
    #expect(chart.selectedDay == nil && read != nil)
    chart.selectedDay = Container.shared.appModel().today
    #expect(chart.selectedDay != nil && chart.rangeChart == read, "nothing reads it again: the chart stayed empty")
    #expect(chart.series != nil)
  }

  @Test("Choosing the minutes of one day drops the paging")
  func minutesDropThePaging() async {
    let chart = await weekly()
    chart.choose(period: .minutes(.m1))
    #expect(!chart.hasOlder)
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

/// The tour holds the demo day on one moment, and the app's copy of the bot's clock stands with it.
@MainActor
@Suite(.container, .serialized) struct TourClockTests {
  @Test func theBotClockStandsWhileTheTourRuns() async throws {
    let answers = ChartAnswers()
    let body = try Data(contentsOf: fixturesDir.appending(path: "status-response-v1.json"))
    answers.answer.withLock { $0 = (ChartAnswers.okStatus, body) }
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: ChartReadStub(answers: answers))
    }
    let clock = MovingClock(try WireTime("2026-11-16T15:00:00.000Z").date)
    Container.shared.now.register { { clock.now } }
    let tour = Tour(enabled: false)
    Container.shared.tour.register { tour }
    tour.replay()
    let model = AppModel()
    model.connection.tour = true
    await model.refresh()
    #expect(model.response != nil)
    let held = model.botNow
    clock.advance(MovingClock.step)
    await model.refresh()
    #expect(abs(model.botNow.timeIntervalSince(held)) < 1)
  }
}
