import Foundation
import Testing
@testable import TickrKit

@Suite("Backtest plot")
struct BacktestPlotTests {
  private let chart: BacktestChart
  private let room = BacktestPlot.Room(scale: 60, times: 20, note: 48)

  init() throws {
    let read = try Wire.decoder().decode(BacktestStockV1.self, from: fixture("backtest-stock-v1.json"))
    let catalog = try Wire.decoder().decode(BacktestV1.self, from: fixture("backtest-v1.json"))
    let stock = try #require(BacktestStock(read, rules: BacktestRules(catalog.sets.first?.rules ?? [])))
    chart = BacktestChart(stock, width: .wide)
  }

  private func drawn(_ chart: BacktestChart, width: Double = 660, height: Double = 420) -> BacktestPlot? {
    BacktestPlot(chart, size: CGSize(width: width, height: height), room: room)
  }

  @Test func aPlaceAndItsTimeAndPriceAgree() throws {
    let plot = try #require(drawn(chart))
    #expect(plot.width == 600 && plot.height == 400)
    #expect(plot.x(chart.range.lowerBound) == 0 && plot.x(chart.range.upperBound) == 600)
    #expect(abs(plot.price(at: plot.y(11)) - 11) < 0.001)
    #expect(abs(plot.time(at: 300).timeIntervalSince(chart.range.lowerBound) - chart.range.length / 2) < 0.001)
  }

  @Test func everyCandleStandsUnderTheNoteAndAboveTheVolume() throws {
    let plot = try #require(drawn(chart))
    let tops = plot.candles.map { plot.y($0.high) }, bottoms = plot.candles.map { plot.y($0.low) }
    #expect(try #require(tops.min()) >= room.note)
    #expect(try #require(bottoms.max()) <= plot.priceHeight)
    #expect(plot.candles.allSatisfy { plot.volume($0) <= plot.height - plot.priceHeight + 0.001 })
  }

  @Test func aNarrowPlotJoinsMinutes() throws {
    let wide = try #require(drawn(chart)), narrow = try #require(drawn(chart, width: 130))
    #expect(wide.minutes == 1 && narrow.minutes > 1)
    #expect(narrow.candles.count < wide.candles.count)
    #expect(drawn(chart, width: 80) == nil)
  }

  @Test func theStretchOfTheBuyIsFramed() throws {
    let plot = try #require(drawn(chart)), framed = try #require(plot.framed)
    let signalled = plot.x(try #require(chart.chosen).signalAt.date)
    #expect(framed.range.contains(signalled) && !framed.open)
    #expect(plot.stretches.contains { $0.contains(signalled) })
  }

  @Test func timesStandOnRoundMinutesWithinThePlot() throws {
    let plot = try #require(drawn(chart))
    #expect(!plot.times.isEmpty)
    #expect(plot.times.allSatisfy { ($0.timeIntervalSince1970 / 60).truncatingRemainder(dividingBy: 5) == 0 })
    #expect(plot.levels == plot.levels.sorted(by: >) && plot.levels.allSatisfy { plot.low < $0 && $0 < plot.high })
  }

  @Test func theStopEndsWhereTheStockWasSold() throws {
    let plot = try #require(drawn(chart)), trade = try #require(chart.chosen)
    #expect(Double(try #require(plot.stopLine.first).x) == plot.x(trade.boughtAt.date))
    #expect(Double(try #require(plot.stopLine.last).x) == plot.x(trade.soldAt.date))
  }

  @Test func whilePlayingOnlyThePastIsDrawn() throws {
    var chart = chart
    chart.player.seek(0.2)
    let plot = try #require(drawn(chart))
    #expect(plot.candles.allSatisfy { $0.start < chart.moment })
    #expect(chart.shownTrades.isEmpty && plot.stopLine.isEmpty)
  }
}
