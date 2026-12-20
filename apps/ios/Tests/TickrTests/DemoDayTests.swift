import Foundation
import Synchronization
import Testing
@testable import Tickr
import TickrDesign
import TickrKit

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
}

/// Answers every request with the status and body set in `answer` (GET /chart for these tests).
struct ChartReadStub: APITransport {
  static let answer = Mutex((status: okStatus, body: Data()))
  static let okStatus = 200
  static let unavailable = 503

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let (status, body) = Self.answer.withLock { ($0.status, $0.body) }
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

  init() {
    Container.shared.apiClient.register { endpoint in
      APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: ChartReadStub())
    }
  }

  func answer(_ status: Int, _ fixture: String) throws {
    let body = try Data(contentsOf: fixturesDir.appending(path: fixture))
    ChartReadStub.answer.withLock { $0 = (status, body) }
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
    try answer(ChartReadStub.unavailable, "error-v1.json")
    let chart = await chart(after: .week)
    #expect(chart.rangeFailure != nil)
    chart.choose(period: .month)
    #expect(chart.range == .fiveYears && chart.timeframe == .mo1)
    #expect(chart.rangeFailure == nil, "Month showed Week's failure")
  }

  @Test("Week's candles are not drawn as Month's")
  func candlesStayWithTheirPeriod() async throws {
    try answer(ChartReadStub.okStatus, "chart-v1.json")
    let chart = await chart(after: .week)
    #expect(chart.rangeChart != nil)
    chart.choose(period: .month)
    #expect(chart.rangeChart == nil, "Month kept Week's candles")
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
