import Testing
@testable import TickrKit

@Suite struct ChartPeriodTests {
  @Test("Every period reads a range and interval pair that GET /chart serves")
  func everyPeriodIsServed() {
    let periods = ChartPeriod.minuteChoices.map(ChartPeriod.minutes) + ChartPeriod.longer
    for period in periods {
      #expect(period.range.intervals.contains(period.timeframe), "\(period)")
    }
  }

  @Test("A period read back from its range and interval is the same period")
  func periodRoundTrips() {
    let periods = ChartPeriod.minuteChoices.map(ChartPeriod.minutes) + ChartPeriod.longer
    for period in periods {
      #expect(ChartPeriod(range: period.range, timeframe: period.timeframe) == period)
    }
    #expect(ChartPeriod.minutes(.m5).isMinutes && !ChartPeriod.day.isMinutes)
  }
}
