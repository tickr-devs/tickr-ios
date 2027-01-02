import Foundation
import Testing
@testable import TickrKit

@Suite("Backtest plot")
struct BacktestPlotTests {
  private let chart: BacktestChart
  private let room = BacktestPlot.Room(scale: 60, times: 20, note: 48)

  init() throws {
    let stock = try BacktestSamples.stock()
    chart = BacktestChart(stock, width: .wide)
  }

  private func drawn(
    _ chart: BacktestChart, width: Double = 660, height: Double = 420, averages: Bool = false
  ) -> BacktestPlot? {
    BacktestPlot(chart, size: CGSize(width: width, height: height), room: room, averages: averages)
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

  // MARK: A whole day

  private func wholeDay(_ stock: BacktestStock, from first: Int? = nil) throws -> BacktestChart {
    var chart = BacktestChart(stock, width: .narrow)
    if let first { chart.pan(by: try BacktestSamples.time(first).timeIntervalSince(chart.range.lowerBound)) }
    return chart
  }

  /// Everything drawn at these prices stands between the plot's top and the volume bars.
  private func holds(_ plot: BacktestPlot, _ prices: Double...) -> Bool {
    prices.allSatisfy { (0...plot.priceHeight).contains(plot.y($0)) }
  }

  @Test func theScaleHoldsTheStopSetBeforeThePartShown() throws {
    let stock = try BacktestSamples.wholeDay(stops: [(600, "9.0000"), (610, "9.4000")])
    #expect(holds(try #require(drawn(try wholeDay(stock, from: 615))), 9.4, 9.9))
    let all = try #require(drawn(try wholeDay(stock)))
    #expect(holds(all, 9, 9.4))
    let after = try #require(drawn(try wholeDay(stock, from: 640)))
    #expect(after.low > 9.5)
  }

  @Test func theScaleHoldsTheSaleBelowTheCandles() throws {
    // The second trade's sale; the chosen first one's stop is over.
    #expect(holds(try #require(drawn(try wholeDay(BacktestSamples.wholeDay(), from: 725))), 9.9))
  }

  @Test func theScaleHoldsEveryLineDrawn() throws {
    let chart = try wholeDay(BacktestSamples.wholeDay(vwap: "12.0000"))
    let plot = try #require(drawn(chart)), averages = try #require(drawn(chart, averages: true))
    #expect(holds(plot, 12) && !holds(plot, 8))
    #expect(holds(averages, 12, 8))
    #expect(plot.line(chart.stock.vwap).count == plot.candles.count && plot.line([]).isEmpty)
  }

  @Test func theStopRisesInSteps() throws {
    let plot = try #require(drawn(try wholeDay(BacktestSamples.wholeDay(stops: [(600, "9.0000"), (610, "9.4000")]))))
    let times = try [600, 610, 610, 630].map { plot.x(try BacktestSamples.time($0)) }
    #expect(plot.stopLine.map { Double($0.x) } == times)
    #expect(plot.stopLine.map { Double($0.y) } == [9, 9, 9.4, 9.4].map(plot.y))
  }

  @Test(arguments: [130.0, 200, 283, 343, 660]) func timesOfAWholeDayLeaveEachOtherRoom(_ width: Double) throws {
    var chart = BacktestChart(try BacktestSamples.wholeDay(), width: .narrow)
    chart.fit(.day)
    let plot = try #require(drawn(chart, width: width)), places = plot.times.map(plot.x)
    #expect(!places.isEmpty)
    #expect(zip(places, places.dropFirst()).allSatisfy { $1 - $0 >= BacktestPlot.tickRoom })
  }

  @Test func onlyMinutesOutsideTheSessionAreShaded() throws {
    // A thin stock: nothing traded from 09:01 to 09:41, nor from 15:31 to 16:09.
    let stock = try BacktestSamples.wholeDay(minutes: Array(500...540) + Array(582...930) + Array(970...1000))
    var chart = BacktestChart(stock, width: .narrow)
    chart.fit(.day)
    let plot = try #require(drawn(chart)), shaded = plot.extendedHours
    #expect(shaded.count == 2)
    #expect(try shaded.first == 0...plot.x(BacktestSamples.time(541)))
    #expect(try shaded.last == plot.x(BacktestSamples.time(970))...plot.width)
    let regular = BacktestChart(try BacktestSamples.wholeDay(minutes: Array(570..<960)), width: .narrow)
    #expect(try #require(drawn(regular)).extendedHours.isEmpty)
  }
}
