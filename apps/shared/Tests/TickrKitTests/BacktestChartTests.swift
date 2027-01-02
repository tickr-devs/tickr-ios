import Foundation
import Testing
@testable import TickrKit

@Suite("Backtest chart")
struct BacktestChartTests {
  private static func stock(_ name: String) throws -> BacktestStock {
    let read = try Wire.decoder().decode(BacktestStockV1.self, from: fixture(name))
    let catalog = try Wire.decoder().decode(BacktestV1.self, from: fixture("backtest-v1.json"))
    return try #require(BacktestStock(read, rules: BacktestRules(catalog.sets.first?.rules ?? [])))
  }

  private let bought: BacktestStock
  private let missed: BacktestStock

  init() throws {
    bought = try Self.stock("backtest-stock-v1.json")
    missed = try Self.stock("backtest-stock-v1.not-bought.json")
  }

  private func at(_ text: String) throws -> Date { try WireTime("2024-01-04T\(text):00.000Z").date }

  @Test func allRulesHeldWhereEveryUsedOneDid() throws {
    let spans = bought.spans(of: .all, until: bought.end)
    let signalled = try at("14:37")
    #expect(spans.contains { $0.since <= signalled && signalled < $0.until })
    #expect(missed.spans(of: .all, until: missed.end).isEmpty)
    #expect(bought.usedSignals.allSatisfy(\.used) && !bought.otherSignals.contains(where: \.used))
  }

  @Test func stretchesCommonToTwoLists() throws {
    func span(_ since: String, _ until: String) throws -> BacktestStock.Span { .init(since: try at(since), until: try at(until)) }
    let found = BacktestStock.both([try span("14:00", "14:10"), try span("14:20", "14:40")],
      [try span("14:05", "14:25"), try span("14:30", "14:35")])
    #expect(found == [try span("14:05", "14:10"), try span("14:20", "14:25"), try span("14:30", "14:35")])
  }

  @Test func candlesJoinMinutesAndKeepTheirExtremes() {
    let all = bought.start...bought.end
    let fives = bought.candles(of: 5, in: all, until: bought.end)
    #expect(bought.candles(of: 1, in: all, until: bought.end).count == bought.bars.count)
    #expect(fives.count == 5)
    #expect(fives.map(\.volume).reduce(0, +) == bought.bars.map(\.volume).reduce(0, +))
    #expect(fives.first?.open == bought.bars.first?.open && fives.last?.close == bought.bars.last?.close)
    #expect(fives[0].high == bought.bars.prefix(5).map(\.high).max())
  }

  @Test func aBoughtStockOpensOnItsTradeWithTheRulesOfThatMinute() throws {
    let chart = BacktestChart(bought, width: .narrow)
    #expect(try chart.heading == .bought(at("14:38"), number: 1, of: 1))
    #expect(chart.met.map { $0.held == $0.all } == true)
    #expect(chart.stage == .sold && chart.held("rise_percent") == true)
    #expect(try chart.range.lowerBound <= at("14:38") && chart.range.upperBound >= at("14:48"))
  }

  @Test func aStockNeverBoughtSaysWhatWasMissing() throws {
    let chart = BacktestChart(missed, width: .narrow)
    #expect(try chart.heading == .closest(at("14:37")))
    #expect(chart.held("rise_percent") == false && chart.held("price_usd") == true)
    #expect(chart.stage == .none)
  }

  @Test func thePlayedDayHidesWhatHasNotHappened() throws {
    var chart = BacktestChart(bought, width: .narrow)
    chart.player.seek(chart.player.share(of: try at("14:30")))
    #expect(chart.heading == .playing(chart.player.minute) && chart.checks == nil)
    #expect(chart.stage == .waiting && chart.held("rise_percent") == false)
    #expect(chart.spans.isEmpty && chart.stop == nil && chart.openResult == nil)
    chart.player.seek(chart.player.share(of: try at("14:42")))
    #expect(chart.stage == .holding && chart.stop != nil)
    let open = try #require(chart.openResult)
    #expect(open > 0)
    #expect(try chart.heading == .bought(at("14:38"), number: 1, of: 1))
  }

  @Test func theShownPartStaysWithinTheDay() {
    var chart = BacktestChart(bought, width: .wide)
    let day = bought.start...bought.end
    chart.pan(by: -100_000)
    #expect(chart.range.lowerBound == day.lowerBound)
    for _ in 0..<10 { chart.zoomIn() }
    #expect(!chart.canZoomIn && chart.zoom == .own)
    chart.pan(by: 100_000)
    #expect(chart.range.upperBound == day.upperBound)
    for _ in 0..<10 { chart.zoomOut() }
    #expect(chart.range == day && !chart.canZoomOut)
  }

  @Test func anIndicatorIsFramedWhereItLedToTheBuy() {
    var chart = BacktestChart(bought, width: .wide)
    chart.choose(.rule("rise_percent"))
    #expect(chart.spanPlace == 0 && chart.spans.count == 1)
    chart.stepSpan(1)
    #expect(chart.spanPlace == 0)
    chart.choose(.rule("unknown"))
    #expect(chart.spanPlace == nil)
  }
}
