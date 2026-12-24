import Foundation

/// Which stretch of the day the chart shows: how many candles fit on screen and where the view
/// starts. Kept by the Chart tab so its controls can zoom and follow the newest candle.
public struct ChartViewport: Equatable, Sendable {
  /// Candles on screen when the chart opens, and the fewest and most zooming allows.
  public static let defaultVisible = 40.0
  public static let fewestVisible = 15.0
  public static let mostVisible = 390.0
  /// Share of the window a replay keeps free after the newest candle: a mark on that candle (the
  /// sale a replay goes to) needs half its size there, or the plot's edge would cut it.
  public static let replayRoom = 0.05

  public var visible = ChartViewport.defaultVisible
  public var scroll = Date.distantPast
  /// Most candles the zoom may show: `mostVisible` until the chart is fitted, then every slot.
  public var most = ChartViewport.mostVisible
  /// Share of the window kept free after the newest candle: 0, but in a replay (`replayRoom`).
  public private(set) var room = 0.0

  /// Seconds of the day on screen.
  public func window(_ series: ChartSeries) -> TimeInterval { visible * series.timeframe.seconds }

  /// Candles on screen: the zoom, or all of them when the day has fewer.
  public func barsShown(_ series: ChartSeries) -> Int {
    min(Int(visible.rounded()), series.candles.count)
  }

  /// Whether a zoom out shows more: up to the whole range (`most`, set when fitted).
  public func canZoomOut(_ series: ChartSeries) -> Bool {
    visible < most
  }

  public var canZoomIn: Bool { visible > Self.fewestVisible }

  /// Whether the newest candle is on screen.
  public func showsEnd(_ series: ChartSeries) -> Bool {
    guard let last = series.candles.last else { return true }
    return last.end <= scroll.addingTimeInterval(window(series))
  }

  /// Show `factor` times as many candles, keeping the right edge where it is.
  public mutating func zoom(by factor: Double, _ series: ChartSeries) {
    let end = scroll.addingTimeInterval(window(series))
    visible = min(max(visible * factor, min(Self.fewestVisible, most)), most)
    scroll = end.addingTimeInterval(-window(series))
    stayInRange(series)
  }

  /// Show `count` candles (within the zoom's limits), keeping the time at `anchor` (0: the left
  /// edge, 1: the right edge) where it is on screen: a pinch zooms around the fingers.
  public mutating func zoom(to count: Double, keeping anchor: Double, _ series: ChartSeries) {
    let share = min(max(anchor, 0), 1)
    let held = scroll.addingTimeInterval(window(series) * share)
    visible = min(max(count, min(Self.fewestVisible, most)), most)
    scroll = held.addingTimeInterval(-window(series) * share)
    stayInRange(series)
  }

  /// Keeps the window inside the range drawn. The chart itself would show a window that leaves the
  /// range moved back into it, while its price scale stays fitted to the candles `scroll` names.
  private mutating func stayInRange(_ series: ChartSeries) {
    guard let first = series.candles.first, let last = series.candles.last else { return }
    let window = window(series)
    // In a replay the slots not played yet are not drawn, so they are no place to scroll to.
    let end = room > 0
      ? last.end.addingTimeInterval(window * room)
      : max(last.end, first.start.addingTimeInterval(most * series.timeframe.seconds))
    scroll = max(first.start, min(scroll, end.addingTimeInterval(-window)))
  }

  /// Every candle on screen, first to last, and the `slots` reserved after them on today's Day
  /// chart.
  public mutating func fit(_ series: ChartSeries, slots: Int) {
    guard !series.candles.isEmpty else { return }
    room = 0
    refit(series, slots: slots)
  }

  /// Every candle, slot and the free room after them on screen.
  private mutating func refit(_ series: ChartSeries, slots: Int) {
    guard let first = series.candles.first else { return }
    most = whole(series, slots: slots)
    visible = most
    scroll = first.start
  }

  /// Candles the whole range takes, the free room after them included.
  private func whole(_ series: ChartSeries, slots: Int) -> Double {
    Double(max(slots, series.candles.count)) / (1 - room)
  }

  /// A replay opens near its minute: the opening zoom over the newest candles, which it then
  /// follows, with `slots` in the whole day.
  public mutating func openReplay(_ series: ChartSeries, slots: Int) {
    room = Self.replayRoom
    most = whole(series, slots: slots)
    visible = min(Self.defaultVisible, most)
    followEnd(series)
  }

  /// Scroll so the newest candle sits at the right edge, or before the free room there.
  public mutating func followEnd(_ series: ChartSeries) {
    guard let last = series.candles.last, let first = series.candles.first else { return }
    scroll = max(first.start, last.end.addingTimeInterval(-window(series) * (1 - room)))
  }

  /// Back to the chart as it opened (`fit`): every candle and today's reserved slots on screen,
  /// so the newest candle shows and new ones keep coming in view (the tools' "Back to live").
  public mutating func backToLive(_ series: ChartSeries) {
    guard let first = series.candles.first else { return }
    visible = most
    scroll = first.start
  }

  /// Whether the window begins after the last candle: a replay went back to before it.
  private func isPast(_ series: ChartSeries) -> Bool {
    series.candles.last.map { scroll >= $0.end } ?? false
  }

  /// Whether the window reaches within one screen of the first candle: time to read older ones.
  public func nearsStart(_ series: ChartSeries) -> Bool {
    guard let first = series.candles.first else { return false }
    return scroll <= first.start.addingTimeInterval(window(series))
  }

  public init() {}

  /// Whether the whole range is on screen: as the chart opened, or zoomed all the way out again.
  public var isFitted: Bool { visible >= most }

  /// A new read of the same chart (a new candle, the last one grown, today's reserve shrinking)
  /// never moves the person's window: a fitted chart stays fitted over what it now holds, a
  /// window that showed the newest candle follows it to the right edge, any other stays where
  /// it was scrolled. `previous` is the series before the read.
  public mutating func take(_ series: ChartSeries, slots: Int, previous: ChartSeries?) {
    if !isFitted, let previous, let shift = ChartPaging.shift(series, after: previous) {
      // Older candles came in front (scrolling back): the drawn times all moved, so the window
      // moves with the candles it showed.
      scroll = scroll.addingTimeInterval(shift)
      // The zoom may now reach out over the older candles too.
      most = max(most, whole(series, slots: slots))
      return
    }
    if isFitted {
      refit(series, slots: slots)
    } else if let previous, showsEnd(previous) || isPast(series) {
      followEnd(series)
    } else if room > 0 {
      // A replay taken back leaves fewer candles than the window was scrolled to.
      stayInRange(series)
    }
  }
}
