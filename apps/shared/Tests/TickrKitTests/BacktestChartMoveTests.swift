import Foundation
import Testing
@testable import TickrKit

/// What a whole day's chart shows after each of a person's moves.
@Suite("Backtest chart moves")
struct BacktestChartMoveTests {
  private var chart: BacktestChart
  private let day: BacktestStock

  init() throws {
    day = try BacktestSamples.wholeDay()
    chart = BacktestChart(day, width: .narrow)
  }

  private func at(_ minute: Int) throws -> Date { try BacktestSamples.time(minute) }

  /// Plays the day up to `minute`.
  private mutating func play(to minute: Int) throws { chart.player.seek(chart.player.share(of: try at(minute))) }

  @Test(arguments: [0.2, 0.5, 0.9]) mutating func aPinchKeepsItsPlace(_ centre: Double) {
    let before = chart.range
    chart.zoom(by: 0.8, around: centre)
    #expect(abs(place(centre, in: chart.range) - place(centre, in: before)) < 0.001)
    chart.zoom(by: 0.01, around: centre)
    #expect(!chart.canZoomIn && abs(place(centre, in: chart.range) - place(centre, in: before)) < 0.001)
    let least = chart.range
    chart.zoom(by: 0.5, around: centre)
    #expect(abs(chart.range.lowerBound.timeIntervalSince(least.lowerBound)) < 0.001)
  }

  private func place(_ centre: Double, in range: ClosedRange<Date>) -> TimeInterval {
    range.lowerBound.timeIntervalSinceReferenceDate + range.length * centre
  }

  @Test mutating func theSecondBuyBringsItsOwnRulesAndItsOwnPart() throws {
    chart.chooseTrade(1)
    #expect(try chart.heading == .bought(at(720), number: 2, of: 2))
    #expect(chart.checks?.map(\.rule) == ["price_usd"] && chart.held("price_usd") == false)
    #expect(try chart.range.contains(at(720)) && chart.range.contains(at(740)) && !chart.range.contains(at(600)))
    #expect(chart.zoom == .trade)
    chart.chooseTrade(2)
    #expect(chart.trade == 1)
  }

  @Test mutating func theWholeDayIsShown() {
    chart.fit(.day)
    #expect(chart.zoom == .day && chart.range == day.start...day.end && !chart.canZoomOut)
  }

  // MARK: Stretches

  @Test mutating func aStepFramesTheNextStretchAndShowsIt() throws {
    chart.choose(.rule("rise_percent"))
    #expect(chart.spans.count == 4 && chart.spanPlace == 1)
    let before = chart.range
    chart.stepSpan(1)
    #expect(try chart.spanPlace == 2 && chart.range.contains(at(712)) && chart.range.length == before.length)
    chart.stepSpan(-2)
    #expect(try chart.spanPlace == 0 && chart.range.contains(at(305)) && chart.zoom == .own)
    chart.stepSpan(-1)
    #expect(chart.spanPlace == 0)
  }

  @Test(arguments: [310, 700]) mutating func aStretchThatOnlyTouchesTheEdgeIsBroughtIn(_ edge: Int) throws {
    // The part shown begins where the first stretch ends, or ends where the third one begins.
    chart.choose(.rule("rise_percent"))
    let bound = edge == 310 ? chart.range.lowerBound : chart.range.upperBound
    chart.pan(by: try at(edge).timeIntervalSince(bound))
    let span = chart.spans[edge == 310 ? 0 : 2]
    #expect(span.until <= chart.range.lowerBound || span.since >= chart.range.upperBound)
    chart.stepSpan(edge == 310 ? -1 : 1)
    #expect(chart.range.lowerBound < span.until && chart.range.upperBound > span.since)
  }

  @Test mutating func aTapChoosesTheStretchNearIt() throws {
    chart.choose(.rule("rise_percent"))
    chart.chooseSpan(at: try at(697), slack: 200)
    #expect(chart.spanPlace == 2)
    chart.chooseSpan(at: try at(800), slack: 200)
    #expect(chart.spanPlace == 2)
    chart.chooseSpan(at: try at(1005), slack: 0)
    #expect(chart.spanPlace == 3)
  }

  @Test mutating func theNoteSaysWhatAStretchBrought() throws {
    chart.choose(.rule("rise_percent"))
    let closed = try #require(chart.spanNote)
    #expect(try closed.since == at(595) && closed.until == at(605))
    #expect(closed.from == 10 && closed.to == 10 && closed.fraction == 0)
    try play(to: 600)
    let open = try #require(chart.spanNote)
    #expect(try open.since == at(595) && open.until == nil)
  }

  // MARK: Playing

  @Test(arguments: [300, 595, 801, 1100, 1200]) mutating func theNewestCandleStaysOnScreen(_ minute: Int) throws {
    // A day opens played to its end with the trade shown, so the play bar is moved twice.
    try play(to: 700)
    try play(to: minute)
    #expect(chart.range.contains(chart.player.minute))
    #expect(chart.range.upperBound >= chart.moment)
  }

  @Test mutating func steppingBackOverTheEdgeKeepsACandle() throws {
    try play(to: 800)
    let edge = chart.range.lowerBound
    chart.player.seek(chart.player.share(of: edge))
    #expect(chart.range.contains(chart.player.minute) && chart.range.lowerBound < edge)
  }

  @Test mutating func theJumpToTheEndShowsTheEnd() throws {
    try play(to: 760)
    chart.player.skipToNextFill()
    #expect(chart.moment == day.end && chart.range.upperBound == day.end)
  }

  @Test mutating func theWholeDayStaysWholeWhileItPlays() throws {
    chart.fit(.day)
    try play(to: 1199)
    #expect(chart.zoom == .day && chart.range == day.start...day.end)
  }

  // MARK: Nothing bought

  @Test func whyARefusedStockWasNotBought() throws {
    let stock = try BacktestSamples.stock("backtest-stock-v1.not-bought.json") { object in
      guard let moment = (object["moments"] as? [[String: Any]])?.first else { return }
      object["moments"] = [moment.merging(["refusal": "positions"]) { $1 }]
    }
    guard case .refused(let time, _) = BacktestChart(stock, width: .wide).heading else { Issue.record("not refused"); return }
    #expect(time == stock.source.moments.first?.at.date)
  }

  @Test func aDayWithoutAMomentSaysNothing() throws {
    let stock = try BacktestSamples.stock("backtest-stock-v1.not-bought.json") { $0["moments"] = [] }
    let chart = BacktestChart(stock, width: .wide)
    #expect(chart.heading == .nothing && chart.checks == nil && chart.met == nil)
  }

  /// `swift test` reads the English defaults only, so the forms are read from the catalog.
  @Test(arguments: [("en", "%arg rule met", "%arg rules met"), ("es", "%arg regla cumplida", "%arg reglas cumplidas")])
  func countsAgreeWithTheirWords(_ language: String, _ one: String, _ other: String) throws {
    let words = try words("kit.backtest.rulesMet", language)
    #expect(words.stringUnit?.value == (language == "en" ? "%1$lld of %#@a2@" : "%1$lld de %#@a2@"))
    let count = try #require(words.substitutions?["a2"])
    #expect(count.argNum == 2)
    #expect(count.variations.plural.mapValues(\.stringUnit.value) == ["one": one, "other": other])
  }

  @Test(arguments: [("en", "%arg day", "%arg days"), ("es", "%arg día", "%arg días")])
  func oneDayIsNotDays(_ language: String, _ one: String, _ other: String) throws {
    let count = try #require(try words("kit.backtest.counting", language).substitutions?["a2"])
    #expect(count.argNum == 2)
    #expect(count.variations.plural.mapValues(\.stringUnit.value) == ["one": one, "other": other])
  }

  private func words(_ key: String, _ language: String) throws -> Catalog.Words {
    let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().appending(path: "Sources/TickrKit/Resources/Localizable.xcstrings")
    let catalog = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
    return try #require(catalog.strings[key]?.localizations?[language])
  }

  /// The parts of a String Catalog read above.
  private struct Catalog: Decodable {
    struct Entry: Decodable { let localizations: [String: Words]? }
    struct Words: Decodable {
      let stringUnit: Unit?
      let substitutions: [String: Count]?
    }
    struct Unit: Decodable { let value: String }
    struct Form: Decodable { let stringUnit: Unit }
    struct Forms: Decodable { let plural: [String: Form] }
    struct Count: Decodable {
      let argNum: Int?
      let variations: Forms
    }

    let strings: [String: Entry]
  }
}
