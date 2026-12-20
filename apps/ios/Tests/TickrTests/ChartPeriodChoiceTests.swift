import Foundation
import Testing
@testable import Tickr
import TickrKit

/// The Chart tab's period row: a period reads its own range and interval, a change drops what
/// was read for the period before, and the minutes chosen last stay for the minutes chip.
@MainActor
@Suite struct ChartPeriodChoiceTests {
  @Test func aPeriodReadsItsRangeAndInterval() {
    let chart = ChartModel()
    chart.choose(period: .week)
    #expect(chart.range == .fiveYears && chart.timeframe == .w1)
    #expect(chart.period == .week)
    chart.choose(period: .month)
    #expect(chart.range == .fiveYears && chart.timeframe == .mo1)
    #expect(chart.period == .month)
    #expect(chart.rangeChart == nil && chart.rangeFailure == nil)
  }

  @Test func theMinutesChosenLastStayThroughLongerPeriods() {
    let chart = ChartModel()
    chart.choose(period: .minutes(.m1))
    chart.choose(period: .day)
    #expect(chart.minutes == .m1)
    #expect(chart.period == .day)
    chart.choose(period: .minutes(.h1))
    #expect(chart.minutes == .h1 && chart.range == .oneDay && chart.timeframe == .h1)
  }
}
