import Foundation

/// The chart of one stock's backtested day as it is on screen: the part of the day shown, the trade
/// and the indicator chosen, and how far the day has been played.
public struct BacktestChart: Equatable, Sendable {
  /// What the chart is fitted to; `own` after a pinch, a drag or a zoom button.
  public enum Zoom: Hashable, Sendable { case trade, day, own }

  /// How many minutes the trade view shows at least, around the trade.
  public enum Width: Sendable {
    case narrow, wide

    /// Minutes a phone shows around a trade.
    static let narrowMinutes = 70.0
    /// Minutes a wide window shows around a trade.
    static let wideMinutes = 150.0

    var minutes: Double { self == .narrow ? Self.narrowMinutes : Self.wideMinutes }
  }

  /// Least minutes before and after the trade, least minutes the chart can show, and how much of
  /// the shown part one zoom step keeps.
  static let margin = 18.0
  static let leastMinutes = 20.0
  static let zoomStep = 0.6
  /// Minutes kept free to the right of the newest candle while the day plays.
  static let lead = 5.0
  /// Around what the trade view is centred when nothing was bought and no minute came close.
  static let quietMinute = 600.0

  public let stock: BacktestStock
  public var player: DayPlayer<BacktestStock> {
    didSet { if player.moment != oldValue.moment { follow() } }
  }
  /// The chosen trade's place in the day's trades.
  public private(set) var trade = 0
  public private(set) var signal = BacktestSignal.all
  /// The stretch chosen by hand; nil: the one of the chosen trade.
  private var picked: Int?
  public private(set) var zoom = Zoom.trade
  /// The part of the day on screen.
  public private(set) var range: ClosedRange<Date>
  let width: Width

  public init(_ stock: BacktestStock, width: Width) {
    self.stock = stock
    self.width = width
    player = DayPlayer(stock, at: stock.end, playing: false)
    range = stock.start...stock.end
    fit(.trade)
  }

  public var trades: [BacktestTradeV1] { stock.source.trades }
  public var chosen: BacktestTradeV1? { trades.indices.contains(trade) ? trades[trade] : nil }
  /// Up to where the day is shown.
  public var moment: Date { player.moment }

  // MARK: The moment the rules are judged at

  /// Which minute the ticks on the indicator buttons are about.
  public enum Heading: Hashable, Sendable {
    /// Bought at this time; which buy of how many.
    case bought(Date, number: Int, of: Int)
    /// All rules held, and this kept the buy from happening.
    case refused(Date, BacktestRefusal)
    /// Never bought: the minute that came closest.
    case closest(Date)
    /// The day is playing and has not come to the buy.
    case playing(Date)
    /// Nothing traded in the buying hours, or the rules have no result for the day.
    case nothing
  }

  public var heading: Heading {
    if moment < stock.end, chosen.map({ moment <= $0.boughtAt.date }) ?? true {
      return .playing(player.minute)
    }
    if let chosen { return .bought(chosen.boughtAt.date, number: trade + 1, of: trades.count) }
    guard let closest = stock.source.moments.first else { return .nothing }
    return closest.refusal.map { .refused(closest.at.date, $0) } ?? .closest(closest.at.date)
  }

  /// The rules as they stood at the chosen buy, or for a stock never bought at its closest minute;
  /// nil while the day plays towards the buy.
  public var checks: [BacktestCheckV1]? {
    if case .playing = heading { return nil }
    let place = chosen == nil ? 0 : trade
    return stock.source.moments.indices.contains(place) ? stock.source.moments[place].checks : nil
  }

  /// Whether `rule` held at the minute of `heading`; nil when that is not known.
  public func held(_ rule: String) -> Bool? {
    if case .playing(let minute) = heading { return stock.holds(rule, at: minute) }
    return checks?.first { $0.rule == rule }?.holds
  }

  /// How many rules of the set held at that minute, and of how many.
  public var met: (held: Int, all: Int)? {
    let used = stock.usedSignals.map(\.rule)
    let known = used.compactMap(held)
    return known.isEmpty ? nil : (known.filter(\.self).count, used.count)
  }

  // MARK: Where the trade stands at the moment shown

  public enum Stage: Hashable, Sendable {
    /// No trade on this day.
    case none
    /// The day has not been played up to the buy.
    case waiting
    case holding
    case sold
  }

  public var stage: Stage { chosen.map(stage) ?? .none }

  public func stage(of trade: BacktestTradeV1) -> Stage {
    if moment <= trade.boughtAt.date { return .waiting }
    return moment <= trade.soldAt.date && moment < stock.end ? .holding : .sold
  }

  /// The chosen trade's stop at the moment shown.
  public var stop: BacktestStopV1? { chosen?.stops.last { $0.since.date < moment } }

  /// What the held trade would bring at the newest price, in USD; slippage of the sale not counted.
  public var openResult: Double? {
    guard stage == .holding, let chosen, let close = stock.close(at: moment) else { return nil }
    return (close - chosen.buyPrice.double) * Double(chosen.shares)
  }

  /// Minutes the chosen trade was held up to the moment shown.
  public var heldMinutes: Int {
    guard let chosen else { return 0 }
    let until = stage == .holding ? moment : chosen.soldAt.date
    return Int(until.timeIntervalSince(chosen.boughtAt.date) / BacktestStock.minute)
  }

  // MARK: Indicators

  public var spans: [BacktestStock.Span] { stock.spans(of: signal, until: moment) }

  /// The stretch framed on the chart: the one picked, else the one that led to the chosen buy, else
  /// the first.
  public var spanPlace: Int? {
    let spans = spans
    guard !spans.isEmpty else { return nil }
    if let picked { return min(picked, spans.count - 1) }
    guard let signalled = chosen?.signalAt.date ?? stock.source.moments.first?.at.date else { return 0 }
    return spans.firstIndex { $0.since <= signalled && signalled < $0.until } ?? 0
  }

  public mutating func choose(_ signal: BacktestSignal) {
    guard signal != self.signal else { return }
    self.signal = signal
    picked = nil
    revealSpan()
  }

  /// The next stretch of the chosen indicator, or the one before.
  public mutating func stepSpan(_ step: Int) {
    guard let place = spanPlace, spans.indices.contains(place + step) else { return }
    picked = place + step
    revealSpan()
  }

  /// Chooses the stretch drawn at `time`, if there is one within `slack` seconds.
  public mutating func chooseSpan(at time: Date, slack: TimeInterval) {
    let near = spans.indices.min { distance(spans[$0], time) < distance(spans[$1], time) }
    guard let near, distance(spans[near], time) <= slack else { return }
    picked = near
  }

  private func distance(_ span: BacktestStock.Span, _ time: Date) -> TimeInterval {
    max(span.since.timeIntervalSince(time), time.timeIntervalSince(span.until), 0)
  }

  public mutating func chooseTrade(_ place: Int) {
    guard trades.indices.contains(place) else { return }
    trade = place
    picked = nil
    fit(.trade)
  }

  // MARK: The part shown

  public mutating func fit(_ zoom: Zoom) {
    self.zoom = zoom
    switch zoom {
    case .day: range = stock.start...stock.end
    case .trade:
      let centre = chosen?.boughtAt.date ?? stock.source.moments.first?.at.date ?? midday
      let until = chosen?.soldAt.date ?? centre
      let free = width.minutes * BacktestStock.minute - until.timeIntervalSince(centre)
      let margin = max(Self.margin * BacktestStock.minute, free / 2)
      show(centre.addingTimeInterval(-margin), until.addingTimeInterval(margin))
    case .own: break
    }
  }

  private var midday: Date {
    WireDate.newYork.startOfDay(for: stock.start).addingTimeInterval(Self.quietMinute * BacktestStock.minute)
  }

  /// Closer for a factor below 1, around `centre` of the shown part (0 to 1).
  public mutating func zoom(by factor: Double, around centre: Double) { zoom(from: range, by: factor, around: centre) }

  /// The same from the part shown as a pinch began.
  public mutating func zoom(from range: ClosedRange<Date>, by factor: Double, around centre: Double) {
    // The length first: the point at `centre` then stays in place at the least length too.
    let length = allowed(range.length * factor)
    let fixed = range.lowerBound.addingTimeInterval(range.length * centre)
    zoom = .own
    show(from: fixed.addingTimeInterval(-length * centre), length: length)
  }

  public mutating func zoomIn() { zoom(by: Self.zoomStep, around: 1 / 2) }
  public mutating func zoomOut() { zoom(by: 1 / Self.zoomStep, around: 1 / 2) }
  public var canZoomIn: Bool { range.length > leastLength }
  public var canZoomOut: Bool { range != stock.start...stock.end }

  /// Moves the shown part by `seconds`, as far as the day goes.
  public mutating func pan(by seconds: TimeInterval) {
    zoom = .own
    move(by: seconds)
  }

  private var leastLength: TimeInterval {
    min(Self.leastMinutes * BacktestStock.minute, stock.end.timeIntervalSince(stock.start))
  }

  private mutating func move(by seconds: TimeInterval) {
    let shift = min(max(seconds, stock.start.timeIntervalSince(range.lowerBound)),
      stock.end.timeIntervalSince(range.upperBound))
    range = range.lowerBound.addingTimeInterval(shift)...range.upperBound.addingTimeInterval(shift)
  }

  /// Shows from `first` to `last`, within the day and never less than the least.
  private mutating func show(_ first: Date, _ last: Date) {
    let length = allowed(last.timeIntervalSince(first))
    let middle = first.addingTimeInterval(last.timeIntervalSince(first) / 2)
    show(from: middle.addingTimeInterval(-length / 2), length: length)
  }

  private mutating func show(from first: Date, length: TimeInterval) {
    let start = min(max(first, stock.start), stock.end.addingTimeInterval(-length))
    range = start...start.addingTimeInterval(length)
  }

  private func allowed(_ length: TimeInterval) -> TimeInterval {
    min(max(length, leastLength), stock.end.timeIntervalSince(stock.start))
  }

  private mutating func revealSpan() {
    guard let place = spanPlace else { return }
    let span = spans[place]
    guard span.until <= range.lowerBound || span.since >= range.upperBound else { return }
    zoom = .own
    let middle = span.since.addingTimeInterval(min(span.until.timeIntervalSince(span.since), range.length) / 2)
    move(by: middle.timeIntervalSince(range.lowerBound) - range.length / 2)
  }

  /// Keeps the newest candle on screen while the day plays or is dragged.
  private mutating func follow() {
    let lead = Self.lead * BacktestStock.minute, before = range
    if moment.addingTimeInterval(lead) > range.upperBound {
      move(by: moment.addingTimeInterval(lead).timeIntervalSince(range.upperBound))
    } else if player.minute < range.lowerBound {
      move(by: player.minute.timeIntervalSince(range.lowerBound) - lead)
    }
    if range != before { zoom = .own }
  }
}

extension ClosedRange<Date> {
  /// Seconds from one end to the other.
  var length: TimeInterval { upperBound.timeIntervalSince(lowerBound) }
}
