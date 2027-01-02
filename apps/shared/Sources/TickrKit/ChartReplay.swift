import Foundation

/// One finished day of one symbol, played again minute by minute: the captured candles up to the
/// moment, what the bot had bought and sold by then and where its stop stood. Built from what the
/// bot recorded (GET /bars, /days/<date> and /events); nothing here is simulated.
public struct ChartReplay: ReplayedDay {
  public let symbol: String
  public let day: WireDate
  /// The day's captured M1 bars, oldest first; never empty.
  public let bars: [BarV1]
  /// The bot's closed trades of the symbol, by entry.
  public let trades: [DayTrade]
  /// Every price the bot put the symbol's stop at, by time.
  let stops: [StopLevel]
  /// Start of the first candle and end of the last one.
  public let start: Date
  public let end: Date

  /// The events whose stop price the bot really put. A refused order also carries the price it
  /// asked for, and a kind newer than the app may mean anything.
  static let stopSetters: Set<DayEventKind> = [.entrySent, .stopPlaced, .stopMoved]

  /// A price the stop was put at, and when.
  struct StopLevel: Equatable, Sendable {
    let at: Date
    let price: Decimal
  }

  /// The replay of `bars`' day; nil without a candle. `events` are the day's (another symbol's are
  /// left out); without them each trade keeps the first stop it was given.
  public init?(bars: BarsV1, trades: [DayTrade], events: [DayEventV1]) {
    guard let first = bars.bars.first, let last = bars.bars.last else { return nil }
    symbol = bars.symbol
    day = bars.day
    self.bars = bars.bars
    self.trades = trades.filter { $0.symbol == bars.symbol }.sorted { $0.openedAt.date < $1.openedAt.date }
    stops = events.filter { $0.symbol == bars.symbol && $0.event.map(Self.stopSetters.contains) == true }
      .sorted { ($0.at.date, $0.seq) < ($1.at.date, $1.seq) }
      .compactMap { event in event.stopPrice.map { StopLevel(at: event.at.date, price: $0.value) } }
    start = first.start.date
    end = last.start.date.addingTimeInterval(Self.minute)
  }

  /// When the bot bought and sold, by time.
  public var fills: [Fill] {
    trades.flatMap { trade in
      [Fill(at: trade.openedAt.date, bought: true, quantity: trade.quantity.value, price: trade.entryPrice.value),
        Fill(at: trade.closedAt.date, bought: false, quantity: trade.quantity.value, price: trade.exitPrice.value)]
    }
    .sorted { $0.at < $1.at }
  }

  /// One purchase or sale of the replayed day.
  public struct Fill: Hashable, Sendable {
    public let at: Date
    public let bought: Bool
    public let quantity: Decimal
    public let price: Decimal
  }

  /// What was known at `moment`: the candles closed by then and the trades up to them.
  public func frame(at moment: Date) -> Frame {
    let seen = bars.prefix { $0.start.date.addingTimeInterval(Self.minute) <= moment }
    let close = seen.last?.close.value
    let open = trades.last { $0.openedAt.date < moment && moment <= $0.closedAt.date }
    let closed = trades.filter { $0.closedAt.date < moment }
    return Frame(
      bars: Array(seen), fills: fills.filter { $0.at < moment }, closed: closed,
      closedResult: closed.reduce(0) { $0 + $1.resultUsd.value },
      position: open.map { trade in
        Position(
          trade: trade, stop: stop(of: trade, at: moment),
          result: close.map { ($0 - trade.entryPrice.value) * trade.quantity.value })
      })
  }

  /// The stop of `trade` at `moment`: the last price it was put at since the trade before ended
  /// (the first is sent with the entry, before it fills), else the trade's first stop.
  func stop(of trade: DayTrade, at moment: Date) -> Decimal? {
    let before = trades.last { $0.closedAt.date <= trade.openedAt.date }?.closedAt.date
    return stops.last { $0.at < moment && $0.at > before ?? .distantPast }?.price ?? trade.stopPrice?.value
  }

  /// The chart at one moment of the replayed day.
  public struct Frame: Equatable, Sendable {
    /// The candles closed by then.
    public let bars: [BarV1]
    public let fills: [Fill]
    public let closed: [DayTrade]
    /// The closed trades' result together, in USD.
    public let closedResult: Decimal
    /// What the bot held; nil while it held nothing.
    public let position: Position?
  }

  /// The position the bot held at one moment.
  public struct Position: Equatable, Sendable {
    public let trade: DayTrade
    public let stop: Decimal?
    /// Its open result at the last candle's close, in USD.
    public let result: Decimal?
  }
}

/// A finished day that can be played again minute by minute.
public protocol ReplayedDay: Equatable, Sendable {
  /// Start of the first candle and end of the last one.
  var start: Date { get }
  var end: Date { get }
  /// What was bought and sold, by time.
  var fills: [ChartReplay.Fill] { get }
}

extension ReplayedDay {
  /// Seconds in one candle.
  static var minute: TimeInterval { TimeInterval(Timeframe.secondsPerMinute) }

  /// Minutes from the first candle to the last one's end.
  public var length: Int { Int((end.timeIntervalSince(start) / Self.minute).rounded()) }

  /// The end of the candle in which `time` falls: the first moment that shows what happened then.
  func moment(after time: Date) -> Date {
    let minutes = (time.timeIntervalSince(start) / Self.minute).rounded(.down) + 1
    return start.addingTimeInterval(minutes * Self.minute)
  }
}

/// How fast a day is played, in its minutes per second.
public enum ReplaySpeed {
  /// Slowest first.
  static let all = [1, 2, 5, 15, 60]
  /// The speed a replay opens at.
  static let opening = 2
  /// Minutes shown before the first purchase when a replay opens.
  static let lead = 15
}

/// The player of the bot's own recorded day.
public typealias ReplayPlayer = DayPlayer<ChartReplay>

extension DayPlayer where Day == ChartReplay {
  /// Opens shortly before the bot's first purchase, on a day without one at the first candle.
  public init(_ replay: ChartReplay) {
    let first = replay.trades.first.map { replay.moment(after: $0.openedAt.date) }
    self.init(replay, at: first?.addingTimeInterval(-ChartReplay.minute * Double(ReplaySpeed.lead)) ?? replay.start)
  }

  public var frame: ChartReplay.Frame { replay.frame(at: moment) }
}

/// Where a replay stands and how fast it runs. Time only comes in through `advance`, so the view
/// that shows it owns the clock.
public struct DayPlayer<Day: ReplayedDay>: Equatable, Sendable {
  /// Minutes of the day per second, slowest first.
  public static var speeds: [Int] { ReplaySpeed.all }
  /// The speed a replay opens at.
  public static var openingSpeed: Int { ReplaySpeed.opening }

  public let replay: Day
  /// The end of the newest candle shown.
  public private(set) var moment: Date
  public private(set) var playing = true
  public private(set) var speed = ReplaySpeed.opening
  /// The part of a minute played since `moment`.
  private var part = 0.0

  /// Opens at `moment`, kept within the day; at the end of the day it stands.
  public init(_ replay: Day, at moment: Date, playing: Bool = true) {
    self.replay = replay
    self.moment = replay.start
    show(moment)
    self.playing = playing && !atEnd
  }

  /// The minute the newest candle shown began, which the bar names.
  public var minute: Date { moment.addingTimeInterval(-Day.minute) }
  public var atEnd: Bool { moment >= replay.end }
  /// How often the day moves on while it plays, per second; 0 while it stands.
  public var pace: Int { playing ? speed : 0 }
  /// How much of the day is shown, 0 to 1.
  public var share: Double { share(of: moment) }

  /// Where `time` lies on the bar, 0 to 1.
  public func share(of time: Date) -> Double {
    min(max(time.timeIntervalSince(replay.start) / replay.end.timeIntervalSince(replay.start), 0), 1)
  }

  /// `seconds` passed: the day moves on by whole minutes and stops at its end.
  public mutating func advance(_ seconds: TimeInterval) {
    guard playing else { return }
    part += seconds * Double(speed)
    let whole = part.rounded(.down)
    guard whole >= 1 else { return }
    part -= whole
    show(moment.addingTimeInterval(whole * Day.minute))
    if atEnd { playing = false }
  }

  /// Plays or pauses; at the end it plays again from the first candle.
  public mutating func toggle() {
    if atEnd { show(replay.start) }
    playing.toggle()
    part = 0
  }

  /// The next speed, after the fastest the slowest.
  public mutating func nextSpeed() {
    let index = Self.speeds.firstIndex(of: speed).map { ($0 + 1) % Self.speeds.count }
    speed = Self.speeds[index ?? 0]
    part = 0
  }

  /// Shows the day up to `share` of it and pauses: the finger moves the bar.
  public mutating func seek(_ share: Double) {
    pause()
    show(replay.start.addingTimeInterval((share * Double(replay.length)).rounded() * Day.minute))
  }

  /// `minutes` on (back when negative), paused.
  public mutating func step(_ minutes: Int) {
    pause()
    show(moment.addingTimeInterval(Double(minutes) * Day.minute))
  }

  /// To the day's next purchase or sale, else to the end; it goes on playing if it was.
  public mutating func skipToNextFill() {
    let next = replay.fills.first { $0.at >= moment }
    show(next.map { replay.moment(after: $0.at) } ?? replay.end)
    part = 0
    if atEnd { playing = false }
  }

  public mutating func pause() {
    playing = false
    part = 0
  }

  /// Stands at `time`, within the day and with at least one candle shown.
  private mutating func show(_ time: Date) {
    moment = min(max(time, replay.start.addingTimeInterval(Day.minute)), replay.end)
  }
}
