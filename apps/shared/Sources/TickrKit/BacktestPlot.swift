import Foundation

/// Where everything of a Backtest chart stands on a plot of a given size: candles, prices, times,
/// trades and the stretches of the chosen indicator. The view only draws what is found here.
public struct BacktestPlot {
  /// What the chart needs around its plot, in points.
  public struct Room: Sendable {
    /// The price scale on the right and the times under the plot.
    public var scale: Double
    public var times: Double
    /// The box that names a stretch, kept clear of the candles at the top.
    public var note: Double

    public init(scale: Double, times: Double, note: Double) {
      self.scale = scale
      self.times = times
      self.note = note
    }
  }

  /// Minutes one candle may stand for, and the least width of its place, in points.
  static let candleMinutes = [1, 2, 5, 10, 15, 30]
  static let candleRoom = 4.4
  /// The body's share of a candle's place.
  static let bodyShare = 0.68
  /// Minutes between two times under the chart, and the width one takes, in points.
  static let tickMinutes = [5, 10, 15, 30, 60, 120, 180, 240, 360, 720]
  static let tickRoom = 62.0
  /// The height one price of the scale takes, in points, and the fewest prices.
  static let priceRoom = 62.0
  static let leastPrices = 3
  /// The volume bars' share of the plot's height, and the free part above and below the prices.
  static let volumeShare = 0.17
  static let priceMargin = 0.12
  /// The free part of a price when a stock did not move at all.
  static let flatMargin = 0.02
  /// Most of the plot's height the note may keep free.
  static let noteMost = 0.45

  public let chart: BacktestChart
  /// The lines drawn over the candles: VWAP, and the two averages where the set uses them.
  public let averages: Bool
  /// The plot without its scale and its times.
  public let width: Double
  public let height: Double
  /// How low the prices reach; the volume bars stand under it.
  public let priceHeight: Double
  /// Minutes of one candle.
  public let minutes: Int
  public let candles: [BacktestStock.Bar]
  public let low: Double
  public let high: Double
  private let most: Double

  /// Nil when there is no room to draw.
  public init?(_ chart: BacktestChart, size: CGSize, room: Room, averages: Bool) {
    let width = Double(size.width) - room.scale, height = Double(size.height) - room.times
    guard width > Self.tickRoom, height > Self.priceRoom else { return nil }
    self.chart = chart
    self.averages = averages
    self.width = width
    self.height = height
    priceHeight = height * (1 - Self.volumeShare)
    let shown = chart.range.length / BacktestStock.minute
    let minutes = Self.candleMinutes.first { width / (shown / Double($0) + 1) >= Self.candleRoom }
      ?? Self.candleMinutes[Self.candleMinutes.count - 1]
    self.minutes = minutes
    let candles = chart.stock.candles(of: minutes, in: chart.range, until: chart.moment)
    self.candles = candles
    most = candles.map(\.volume).max() ?? 0
    let stock = chart.stock
    let lines = averages ? [stock.vwap, stock.fastAverage, stock.slowAverage] : [stock.vwap]
    let (low, high) = Self.prices(chart, candles, lines)
    let pad = high > low ? (high - low) * Self.priceMargin : max(high * Self.flatMargin, .leastNonzeroMagnitude)
    self.low = low - pad
    // The note stands over the candles: they start under it.
    let free = chart.spans.isEmpty ? 0 : min(room.note / priceHeight, Self.noteMost)
    self.high = high + max(pad, (high - low + pad) * free / (1 - free))
  }

  /// The lowest and highest price on screen: of the candles, the lines over them, the shown trades
  /// and the chosen one's stop while it is in force.
  private static func prices(
    _ chart: BacktestChart, _ candles: [BacktestStock.Bar], _ lines: [[Double]]
  ) -> (Double, Double) {
    let range = chart.range
    var found = candles.flatMap { [$0.low, $0.high] }
    for line in lines { found += candles.compactMap { line.indices.contains($0.last) ? line[$0.last] : nil } }
    for trade in chart.shownTrades {
      if range.contains(trade.boughtAt.date) { found.append(trade.buyPrice.double) }
      if chart.stage(of: trade) == .sold, range.contains(trade.soldAt.date) { found.append(trade.sellPrice.double) }
    }
    found += chart.stopSteps.filter { $0.since <= range.upperBound && $0.until >= range.lowerBound }.map(\.price)
    guard let low = found.min(), let high = found.max() else {
      let close = chart.stock.source.previousClose.double
      return (close, close)
    }
    return (low, high)
  }

  // MARK: Places

  public func x(_ time: Date) -> Double {
    time.timeIntervalSince(chart.range.lowerBound) / chart.range.length * width
  }

  public func y(_ price: Double) -> Double { (high - price) / (high - low) * priceHeight }

  public func time(at x: Double) -> Date {
    chart.range.lowerBound.addingTimeInterval(x / width * chart.range.length)
  }

  public func price(at y: Double) -> Double { high - y / priceHeight * (high - low) }

  /// Seconds `points` of the plot stand for.
  public func seconds(_ points: Double) -> TimeInterval { points / width * chart.range.length }

  /// A candle's middle, and its body's width.
  public func middle(_ candle: BacktestStock.Bar) -> Double {
    x(candle.start.addingTimeInterval(Double(minutes) * BacktestStock.minute / 2))
  }

  public var bodyWidth: Double {
    max(1, Double(minutes) * BacktestStock.minute / chart.range.length * width * Self.bodyShare)
  }

  /// Height of a candle's volume bar, from the plot's bottom.
  public func volume(_ candle: BacktestStock.Bar) -> Double {
    most > 0 ? candle.volume / most * height * Self.volumeShare : 0
  }

  /// The candle nearest to `x`.
  public func candle(at x: Double) -> BacktestStock.Bar? {
    candles.min { abs(middle($0) - x) < abs(middle($1) - x) }
  }

  /// The part of the plot between two times; nil when none of it is on screen.
  public func stretch(_ since: Date, _ until: Date) -> ClosedRange<Double>? {
    let left = max(x(since), 0), right = min(x(until), width)
    return right > left ? left...right : nil
  }

  // MARK: What is drawn

  /// The hours outside the regular session, as far as the stock traded in them: the bot says of each
  /// minute which part of the day it lies in, and minutes without a trade are in no candle.
  public var extendedHours: [ClosedRange<Double>] {
    let bars = chart.stock.source.bars
    return [
      bars.last { $0.session == .pre }.flatMap {
        stretch(chart.stock.start, $0.start.date.addingTimeInterval(BacktestStock.minute))
      },
      bars.first { $0.session == .after }.flatMap { stretch($0.start.date, chart.stock.end) },
    ].compactMap(\.self)
  }

  /// The chosen indicator's stretches, those closer than a point drawn as one.
  public var stretches: [ClosedRange<Double>] {
    chart.spans.compactMap { stretch($0.since, $0.until) }.reduce(into: []) { found, next in
      if let last = found.last, next.lowerBound - last.upperBound < 1 {
        found[found.count - 1] = last.lowerBound...max(last.upperBound, next.upperBound)
      } else {
        found.append(next)
      }
    }
  }

  /// The framed stretch; `open` while it still holds at the moment shown.
  public var framed: (range: ClosedRange<Double>, open: Bool)? {
    guard let place = chart.spanPlace else { return nil }
    let span = chart.spans[place]
    return stretch(span.since, span.until).map { ($0, span.until >= chart.moment && chart.moment < chart.stock.end) }
  }

  /// The prices of the scale, highest first.
  public var levels: [Double] {
    let count = max(Self.leastPrices, Int(priceHeight / Self.priceRoom))
    let gap = (high - low) / Double(count)
    return (0..<count).map { place -> Double in high - gap / 2 - gap * Double(place) }
  }

  /// The times under the plot, on round minutes, whole within it.
  public var times: [Date] {
    let shown = chart.range.length / BacktestStock.minute
    let step = Double(Self.tickMinutes.first { shown / Double($0) * Self.tickRoom <= width }
      ?? Self.tickMinutes[Self.tickMinutes.count - 1]) * BacktestStock.minute
    let midnight = WireDate.newYork.startOfDay(for: chart.stock.start)
    let first = (chart.range.lowerBound.timeIntervalSince(midnight) / step).rounded(.up) * step
    let end = chart.range.upperBound.timeIntervalSince(midnight)
    let whole = Self.tickRoom / 2...width - Self.tickRoom / 2
    return stride(from: first, through: end, by: step).map(midnight.addingTimeInterval)
      .filter { whole.contains(x($0)) }
  }

  /// A line of the stock through the candles shown.
  public func line(_ values: [Double]) -> [CGPoint] {
    candles.compactMap { candle in
      values.indices.contains(candle.last) ? CGPoint(x: middle(candle), y: y(values[candle.last])) : nil
    }
  }

  /// The chosen trade's stop as steps, up to the sale or the moment shown.
  public var stopLine: [CGPoint] {
    chart.stopSteps.flatMap { [CGPoint(x: x($0.since), y: y($0.price)), CGPoint(x: x($0.until), y: y($0.price))] }
  }
}

extension BacktestChart {
  /// The trades bought by the moment shown.
  public var shownTrades: [BacktestTradeV1] { trades.filter { stage(of: $0) != .waiting } }

  /// The chosen trade's stops by the moment shown, oldest first: each until the next one, the sale
  /// or that moment.
  var stopSteps: [(since: Date, until: Date, price: Double)] {
    guard let chosen else { return [] }
    let stops = chosen.stops.filter { $0.since.date < moment }
    let ends = stops.dropFirst().map(\.since.date) + [min(chosen.soldAt.date, moment)]
    return zip(stops, ends).map { ($0.since.date, max($0.since.date, $1), $0.price.double) }
  }

  /// What the framed stretch brought.
  public var spanNote: SpanNote? {
    guard let place = spanPlace, let change = stock.change(over: spans[place], until: moment) else { return nil }
    let span = spans[place]
    let open = span.until >= moment && moment < stock.end
    return SpanNote(since: span.since, until: open ? nil : span.until, from: change.from, to: change.to,
      fraction: change.fraction)
  }

  /// A stretch's two ends, the prices there and the change between them; `until` is nil while it
  /// still holds.
  public struct SpanNote: Equatable, Sendable {
    public let since: Date
    public let until: Date?
    public let from: Double
    public let to: Double
    public let fraction: Double
  }
}
