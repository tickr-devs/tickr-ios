import Foundation

/// One stock's past day of the backtest, ready to draw and to play again: its minutes, its lines,
/// its simulated trades and when each indicator held.
public struct BacktestStock: ReplayedDay {
  /// One minute of the day, or several drawn as one candle.
  public struct Bar: Hashable, Sendable {
    public let start: Date
    public let open: Double
    public internal(set) var high: Double
    public internal(set) var low: Double
    public internal(set) var close: Double
    public internal(set) var volume: Double
    public let extended: Bool
    /// The place of its last minute in `bars`, for the lines.
    public internal(set) var last: Int
  }

  /// A stretch of the day on which a signal held.
  public struct Span: Hashable, Sendable {
    public let since: Date
    public let until: Date
  }

  public let source: BacktestStockV1
  /// Oldest first; never empty.
  public let bars: [Bar]
  public let vwap: [Double]
  public let fastAverage: [Double]
  public let slowAverage: [Double]
  /// When the simulated rules bought, as they are on.
  public let hours: ClosedRange<Date>?
  public let start: Date
  public let end: Date
  public let fills: [ChartReplay.Fill]
  /// When every rule of the set held at once, within the buying hours.
  public let allRules: [Span]
  private let spans: [String: [Span]]

  /// Nil for a day without a candle. `rules` are the ones the day was simulated with.
  public init?(_ source: BacktestStockV1, rules: BacktestRules) {
    guard let first = source.bars.first, let last = source.bars.last else { return nil }
    self.source = source
    bars = source.bars.enumerated().map { index, bar in
      Bar(start: bar.start.date, open: bar.open.double, high: bar.high.double, low: bar.low.double,
        close: bar.close.double, volume: bar.volume.double, extended: bar.extended, last: index)
    }
    vwap = source.vwap.map(\.double)
    fastAverage = source.fastAverage.map(\.double)
    slowAverage = source.slowAverage.map(\.double)
    start = first.start.date
    end = last.start.date.addingTimeInterval(Self.minute)
    fills = source.trades.flatMap { trade in
      [ChartReplay.Fill(at: trade.boughtAt.date, bought: true, quantity: Decimal(trade.shares), price: trade.buyPrice.value),
        ChartReplay.Fill(at: trade.soldAt.date, bought: false, quantity: Decimal(trade.shares), price: trade.sellPrice.value)]
    }
    .sorted { $0.at < $1.at }
    let midnight = WireDate.newYork.startOfDay(for: first.start.date)
    func at(_ rule: String) -> Date? {
      rules.value(.entry, rule).flatMap(BacktestRules.minutes).map { midnight.addingTimeInterval(Double($0) * Self.minute) }
    }
    if let from = at(BacktestRules.fromTime), let to = at(BacktestRules.toTime), from <= to {
      hours = from...to.addingTimeInterval(Self.minute)
    } else {
      hours = nil
    }
    spans = Dictionary(source.signals.map { signal in
      (signal.rule, signal.spans.map { Span(since: $0.since.date, until: $0.until.date) })
    }, uniquingKeysWith: { first, _ in first })
    let used = source.signals.filter(\.used).compactMap { [spans] in spans[$0.rule] }
    let within = hours.map { [Span(since: $0.lowerBound, until: $0.upperBound)] }
    let start = [Span(since: start, until: end)]
    allRules = used.isEmpty ? [] : used.reduce(within ?? start, Self.both)
  }

  /// The rules of the set that are judged by the minute, and the indicators not in it, each in the
  /// bot's order with those that change during the day first.
  public var usedSignals: [BacktestSignalV1] { ordered(used: true) }
  public var otherSignals: [BacktestSignalV1] { ordered(used: false) }

  /// Signals that hold most of the day come last.
  static let steady = Set([BacktestRule.risePercent, .priceUsd, .tradedUsd].map(\.rawValue))

  private func ordered(used: Bool) -> [BacktestSignalV1] {
    let found = source.signals.filter { $0.used == used }
    return found.filter { !Self.steady.contains($0.rule) } + found.filter { Self.steady.contains($0.rule) }
  }

  /// When `signal` held, in the part of the day shown by `moment`.
  public func spans(of signal: BacktestSignal, until moment: Date) -> [Span] {
    let all = switch signal {
    case .all: allRules
    case .rule(let rule): spans[rule] ?? []
    }
    return all.compactMap { span in
      span.since < moment ? Span(since: span.since, until: min(span.until, moment)) : nil
    }
  }

  /// Whether `rule` held on the minute that began at `minute`.
  public func holds(_ rule: String, at minute: Date) -> Bool {
    spans[rule]?.contains { $0.since <= minute && minute < $0.until } ?? false
  }

  /// The price when a stretch began and at the first trade after it, and the change between them.
  public func change(over span: Span, until moment: Date) -> (from: Double, to: Double, fraction: Double)? {
    let shown = bars.prefix { $0.start < moment }
    guard let first = shown.first(where: { $0.start >= span.since }),
      let last = shown.first(where: { $0.start >= span.until }) ?? shown.last, first.close > 0 else { return nil }
    return (first.close, last.close, last.close / first.close - 1)
  }

  /// Candles of `minutes` minutes that closed by `moment`, between two times.
  public func candles(of minutes: Int, in range: ClosedRange<Date>, until moment: Date) -> [Bar] {
    let length = Double(minutes) * Self.minute
    let midnight = WireDate.newYork.startOfDay(for: start)
    var found: [Bar] = []
    for bar in bars where bar.start < moment {
      let slot = midnight.addingTimeInterval((bar.start.timeIntervalSince(midnight) / length).rounded(.down) * length)
      guard slot.addingTimeInterval(length) > range.lowerBound, slot < range.upperBound else { continue }
      if let index = found.indices.last, found[index].start == slot {
        found[index].high = max(found[index].high, bar.high)
        found[index].low = min(found[index].low, bar.low)
        found[index].close = bar.close
        found[index].volume += bar.volume
        found[index].last = bar.last
      } else {
        found.append(Bar(start: slot, open: bar.open, high: bar.high, low: bar.low, close: bar.close,
          volume: bar.volume, extended: bar.extended, last: bar.last))
      }
    }
    return found
  }

  /// The close of the newest minute shown at `moment`.
  public func close(at moment: Date) -> Double? { bars.last { $0.start < moment }?.close }

  /// The stretches common to two lists, both in time order.
  static func both(_ first: [Span], _ second: [Span]) -> [Span] {
    var found: [Span] = []
    var left = first[...], right = second[...]
    while let one = left.first, let two = right.first {
      let since = max(one.since, two.since), until = min(one.until, two.until)
      if since < until { found.append(Span(since: since, until: until)) }
      if one.until < two.until { left.removeFirst() } else { right.removeFirst() }
    }
    return found
  }
}

/// What the chart shades: when all rules of the set held at once, or one indicator.
public enum BacktestSignal: Hashable, Sendable {
  case all
  case rule(String)
}

extension DecimalString {
  /// For drawing; money keeps its `value`.
  var double: Double { NSDecimalNumber(decimal: value).doubleValue }
}
