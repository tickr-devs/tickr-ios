import Foundation
import Observation

/// The replay of a finished day on one symbol's chart: reads the day from the bot, then plays it.
/// Both apps' charts draw its `frame` while it is open.
@MainActor
@Observable
public final class ReplaySession {
  public enum Phase: Equatable {
    case closed
    case loading
    /// The day could not be read, and why, in the person's language; nil when the bot gave only
    /// its own technical words.
    case failed(String?)
    /// The symbol has no candles on the day.
    case empty
    case open
  }

  /// The shortest time between two steps while it plays, in seconds: faster than one minute per
  /// this time, several minutes come at once.
  static let shortestStep = 0.1
  /// Most steps one wake moves the day on: the time the app stood in the background is not played.
  static let mostSteps = 2.0

  public private(set) var phase = Phase.closed
  public private(set) var symbol: String?
  public private(set) var day: WireDate?
  /// The day's trades and symbols with candles, kept while another symbol of the day is read.
  public private(set) var record: DayV1?
  /// Set by the controls; the chart is told of a new minute only.
  public var player: ReplayPlayer? {
    didSet { if player?.moment != oldValue?.moment || player?.replay != oldValue?.replay { drawn() } }
  }
  /// Draws the chart again at the minute shown.
  @ObservationIgnored public var drawn: @MainActor () -> Void = {}
  /// Counts the days asked for: a slower answer to an older one is dropped.
  @ObservationIgnored private var request = 0

  public init() {}

  public var isOpen: Bool { phase != .closed }
  /// The chart at the minute shown; nil until the day is read.
  public var frame: ChartReplay.Frame? { player?.frame }

  /// The days that can be replayed, newest first: finished ones the bot recorded.
  public static func days(_ days: [DaySummary], today: WireDate?) -> [DaySummary] {
    guard let today else { return [] }
    return days.filter { $0.day < today && $0.hasBars && $0.session != .closed }.sorted { $0.day > $1.day }
  }

  /// Reads `symbol`'s `day` and plays it. All three reads must succeed: without the events the stop
  /// would stand where it no longer was.
  public func open(_ symbol: String, day: WireDate, from api: APIClient) async {
    request += 1
    let asked = request
    if day != self.day { record = nil }
    self.symbol = symbol
    self.day = day
    phase = .loading
    player = nil
    drawn()
    do {
      async let bars = api.bars(symbol: symbol, day: day)
      async let events = api.events(day: day)
      let trades = try await api.day(day)
      guard asked == request else { return }
      record = trades
      let told = try await events
      let candles = try await bars
      guard asked == request else { return }
      // The bot answers without events when it could not read its journal.
      if told.cause != nil {
        phase = .failed(nil)
        return
      }
      let replay = ChartReplay(bars: candles, trades: trades.trades, events: told.events)
      phase = replay == nil ? .empty : .open
      player = replay.map(ReplayPlayer.init)
    } catch {
      guard asked == request else { return }
      phase = .failed(ErrorText.cause(error))
    }
  }

  public func close() {
    request += 1
    phase = .closed
    symbol = nil
    day = nil
    record = nil
    player = nil
    drawn()
  }

  /// Candles of `timeframe` the whole day takes, minutes without trades left out.
  public func slots(_ timeframe: Timeframe) -> Int? {
    player.map { ChartSeries(bars: $0.replay.bars, timeframe: timeframe).candles.count }
  }

  /// How often the day moves on while it plays, per second; 0 while it stands. A new pace restarts
  /// `run`.
  public var pace: Int { player.map { $0.playing ? $0.speed : 0 } ?? 0 }

  /// Moves the day on at its speed until it is paused or ends; run by one view on screen, so a
  /// hidden chart stands still. It wakes once for each minute shown, on `clock`.
  public func run(on clock: some Clock<Duration> = ContinuousClock()) async {
    guard pace > 0 else { return }
    let step = max(1 / Double(pace), Self.shortestStep)
    var last = clock.now
    while !Task.isCancelled, pace > 0 {
      try? await clock.sleep(for: .seconds(step))
      guard !Task.isCancelled else { return }
      let now = clock.now
      player?.advance(min(last.duration(to: now) / .seconds(1), step * Self.mostSteps))
      last = now
    }
  }
}
