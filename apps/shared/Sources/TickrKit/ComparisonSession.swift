import Foundation
import Observation

/// The symbols compared with the chart's own: which ones are chosen, and their candles read from
/// where the chart reads its own (`DayBars`, GET /chart).
@MainActor @Observable
public final class ComparisonSession {
  /// A chosen symbol and its place among the comparison colours, kept while others come and go.
  public struct Pick: Equatable, Identifiable, Sendable {
    public let symbol: String
    public let place: Int
    public var id: String { symbol }
  }

  /// What the chart shows: a change of it reads the compared symbols again.
  public struct Reading: Hashable, Sendable {
    let endpoint: APIClient.Endpoint
    let day: WireDate?
    let live: Bool
    let interval: Timeframe
    let range: ChartRange
    /// Start of the chart's first candle: the compared symbols are read back to it.
    let first: Date?
    /// The link to the bot is up: what a cut left unread is read when it comes back.
    let linked: Bool
    /// The compared symbols; filled in by the session.
    fileprivate(set) var symbols: [String] = []

    public init(
      endpoint: APIClient.Endpoint, day: WireDate?, live: Bool, interval: Timeframe, range: ChartRange, first: Date?,
      linked: Bool = true
    ) {
      self.endpoint = endpoint
      self.day = day
      self.live = live
      self.interval = interval
      self.range = range
      // A day is read whole.
      self.first = range == .oneDay ? nil : first
      self.linked = linked
    }
  }

  /// Between reads of candles that still change: the bot keeps market data a while.
  public static let reload = Duration.seconds(60)

  /// The candles read of one symbol; the pages of a range, so older ones stay under a fresh one.
  private enum Read: Equatable {
    case day(DayBars)
    case range(ChartV1)

    /// Why there are no candles of the symbol; nil when there are some.
    var emptyCause: String? {
      switch self {
      case .day(.marketData(let chart)), .range(let chart):
        chart.bars.isEmpty ? chart.causeText ?? String(localized: ComparisonWords.noCandles) : nil
      case .day(.capture(let captured)):
        captured.bars.isEmpty ? String(localized: ComparisonWords.notRecorded) : nil
      }
    }

    func candles(_ interval: Timeframe) -> [Candle] {
      switch self {
      case .day(.capture(let captured)): Candles.make(captured.bars, timeframe: interval)
      case .day(.marketData(let chart)), .range(let chart): Candles.chart(chart.bars, interval: interval)
      }
    }
  }

  /// A read with its candles, built once: the chart asks for the comparison at every step of a scroll.
  private struct Kept {
    let read: Read
    let interval: Timeframe
    let candles: [Candle]

    init(_ read: Read, _ interval: Timeframe) {
      self.read = read
      self.interval = interval
      candles = read.candles(interval)
    }
  }

  public private(set) var picks: [Pick] = []
  private var reads: [String: Kept] = [:]
  /// Why a compared symbol has no candles: its read's cause, by symbol.
  public private(set) var failures: [String: String] = [:]
  /// The interval, range and day `reads` are of.
  @ObservationIgnored private var readOf: Reading?
  /// The last comparison built, reused while its candles stay the same.
  @ObservationIgnored private var built: (candles: [Candle], others: [ChartComparison.Other], comparison: ChartComparison)?

  @ObservationIgnored private let reload: Duration

  /// Tests give a shorter `reload`.
  public init(reload: Duration = ComparisonSession.reload) { self.reload = reload }

  /// Symbols are compared: the chart's scale reads in percent.
  public var isOpen: Bool { !picks.isEmpty }
  /// Another symbol still fits.
  public var hasRoom: Bool { picks.count < ChartComparison.most }

  /// Compares with `symbol`, or no longer; beyond `ChartComparison.most` none is added.
  public func toggle(_ symbol: String) {
    if let index = picks.firstIndex(where: { $0.symbol == symbol }) {
      picks.remove(at: index)
      reads[symbol] = nil
      failures[symbol] = nil
    } else if let place = (0..<ChartComparison.most).first(where: { place in !picks.contains { $0.place == place } }) {
      picks.append(Pick(symbol: symbol, place: place))
    }
  }

  /// The chart shows `symbol` now: it is not compared with itself, so its place is free again.
  public func show(_ symbol: String?) {
    if let symbol, picks.contains(where: { $0.symbol == symbol }) { toggle(symbol) }
  }

  public func close() {
    guard isOpen else { return }
    picks = []
    reads = [:]
    failures = [:]
    readOf = nil
  }

  /// What to read beside a chart of `symbol` that shows `reading`; nil while nothing is compared.
  public func reading(beside symbol: String?, _ reading: Reading) -> Reading? {
    var reading = reading
    reading.symbols = picks.map(\.symbol).filter { $0 != symbol }
    return reading.symbols.isEmpty ? nil : reading
  }

  /// Reads the compared symbols' candles and, while they still change, again and again until
  /// cancelled; run by the chart on screen. A failed read keeps the candles read before it; without
  /// any, its cause stands in `failures`.
  public func follow(_ reading: Reading?, from client: APIClient) async {
    guard let reading else { return }
    if let readOf, readOf.interval != reading.interval || readOf.range != reading.range || readOf.day != reading.day
      || readOf.endpoint != reading.endpoint {
      reads = [:]
      failures = [:]
    }
    readOf = reading
    let changes = reading.live && reading.interval.isIntraday
    repeat {
      for symbol in reading.symbols {
        let answer: Result<Read?, any Error>
        do {
          answer = .success(try await Self.read(symbol, reading, reads[symbol]?.read, from: client))
        } catch {
          answer = .failure(error)
        }
        // A symbol taken off while it was read is not compared any more.
        guard !Task.isCancelled else { return }
        guard picks.contains(where: { $0.symbol == symbol }) else { continue }
        keep(answer, of: symbol, reading.interval)
      }
      guard changes else { return }
      try? await Task.sleep(for: reload)
    } while !Task.isCancelled
  }

  private func keep(_ answer: Result<Read?, any Error>, of symbol: String, _ interval: Timeframe) {
    switch answer {
    case .success(let read):
      let cause = read?.emptyCause
      // Today falls back to the bot's capture while market data refuses: an empty one says nothing
      // about the candles read before it.
      if cause != nil, reads[symbol]?.candles.isEmpty == false { return }
      failures[symbol] = cause
      if let read, read != reads[symbol]?.read { reads[symbol] = Kept(read, interval) }
    case .failure(let error):
      if reads[symbol] == nil { failures[symbol] = ErrorText.cause(error) }
    }
  }

  private static func read(_ symbol: String, _ reading: Reading, _ last: Read?, from client: APIClient) async throws -> Read? {
    guard reading.range != .oneDay else {
      guard let day = reading.day else { return nil }
      // Today from market data, a recorded day from the bot's capture, as the chart's own candles.
      guard reading.live else { return .day(.capture(try await client.bars(symbol: symbol, day: day))) }
      return .day(try await DayBars.read(client, symbol: symbol, day: day, today: day, interval: reading.interval))
    }
    // On a recorded day the range ends on that day, as the chart's own.
    var chart = try await client.chart(
      symbol: symbol, interval: reading.interval, range: reading.range, through: reading.live ? nil : reading.day)
    if case .range(let older) = last { chart = chart.prepending(older) ?? chart }
    while let first = reading.first, let start = chart.bars.first?.start.date, start > first, let before = chart.nextBefore {
      // As on the chart, an older page that cannot be read leaves the candles read so far.
      guard let older = try? await client.chart(
        symbol: symbol, interval: reading.interval, range: reading.range, before: before) else { break }
      guard let joined = chart.prepending(older), joined.nextBefore != before else { break }
      chart = joined
    }
    return .range(chart)
  }

  /// The comparison over the shown symbol's `candles` (real times); nil while nothing is compared.
  public func comparison(_ symbol: String?, over candles: [Candle], _ interval: Timeframe) -> ChartComparison? {
    let others = picks.filter { $0.symbol != symbol }.map { pick in
      ChartComparison.Other(symbol: pick.symbol, place: pick.place, candles: self.candles(pick.symbol, interval))
    }
    guard !others.isEmpty else { return nil }
    if let built, built.candles == candles, built.others == others { return built.comparison }
    let comparison = ChartComparison(candles: candles, others: others)
    built = (candles, others, comparison)
    return comparison
  }

  /// The candles read of `symbol` in `interval`; none while they are read or in another interval.
  private func candles(_ symbol: String, _ interval: Timeframe) -> [Candle] {
    guard let kept = reads[symbol], kept.interval == interval else { return [] }
    return kept.candles
  }
}
