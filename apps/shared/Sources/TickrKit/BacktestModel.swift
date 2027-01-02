import Foundation
import Observation

/// The Backtest screens' state, one for the app: the set of rules looked at, the past days it is
/// tried on, the run on the server and the day and stock opened from it. Nothing here reaches the
/// bot's trading.
@MainActor
@Observable
public final class BacktestModel {
  /// The parts of the screen.
  public enum Part: Hashable, Sendable, CaseIterable { case day, result, rules }

  /// Which stocks of the day the list shows.
  public enum Filter: Hashable, Sendable, CaseIterable { case bought, gainers, losers, all }

  /// Seconds between two reads of a run, and how long a change of a rule waits for the next one
  /// before it is saved and calculated.
  static let runSeconds = 1.0
  static let settleSeconds = 0.7
  /// Past days chosen when the screen first opens.
  static let openingDays = 10
  /// Trades listed until "Show all".
  public static let listedTrades = 8
  /// Most the bot sends in one list.
  static let mostTrades = 500
  /// The number after the title of the second set with one title.
  static let secondCopy = 2

  // MARK: What is shown

  public internal(set) var catalog: BacktestV1?
  public internal(set) var catalogFailure: String?
  public var part = Part.day { didSet { if part != oldValue { partChanged() } } }
  /// The set chosen; its rules as they stand on screen, changed or not.
  public internal(set) var setID: String?
  public internal(set) var rules: BacktestRules?
  public internal(set) var first: WireDate?
  public internal(set) var last: WireDate?
  public internal(set) var run: BacktestRunV1?
  /// Why the run could not be started or read.
  public internal(set) var runFailure: String?
  /// A run was asked for and its first answer is not here yet.
  public internal(set) var starting = false
  /// The result before the last change of a rule.
  public internal(set) var before: DecimalString?
  /// Why the last change of a set was not saved.
  public internal(set) var saveFailure: String?
  /// The set a change of a built-in one was copied into, until the person has seen it said.
  public var copied: String?

  public internal(set) var day: WireDate?
  public internal(set) var stocks: BacktestDayV1?
  public internal(set) var stocksFailure: String?
  public var filter = Filter.bought
  public internal(set) var symbol: String?
  public var chart: BacktestChart?
  public internal(set) var chartFailure: String?

  public internal(set) var order = BacktestOrder.best
  public internal(set) var trades: BacktestTradesV1?
  public internal(set) var allTrades = false
  /// The other sets' results over the same days, by set, as far as they are calculated.
  public internal(set) var compared: [String: BacktestRunV1] = [:]

  /// How much of the day a chart opens with; a layout sets its own as it comes on screen.
  @ObservationIgnored public var width: BacktestChart.Width
  @ObservationIgnored var api: (@MainActor () -> APIClient)?
  @ObservationIgnored var source: URL?
  @ObservationIgnored let pause: @Sendable (Double) async throws -> Void
  /// The work in hand: the run with what follows from it, a settling change, the day, the stock.
  @ObservationIgnored var running: Task<Void, Never>?
  @ObservationIgnored var settling: Task<Void, Never>?
  /// The save in hand; it is never cut off, so no second copy of a set appears.
  @ObservationIgnored var saving: Task<Void, Never>?
  @ObservationIgnored var readingDay: Task<Void, Never>?
  @ObservationIgnored var readingStock: Task<Void, Never>?
  /// The rules changed and are not saved yet.
  public internal(set) var unsaved = false
  /// Counts the changes, to see one made while an earlier one was being saved.
  @ObservationIgnored var edits = 0
  /// The trade to show once its chart is read.
  @ObservationIgnored var opening: BacktestTradeV1?

  public init(
    width: BacktestChart.Width,
    pause: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
  ) {
    self.width = width
    self.pause = pause
  }

  // MARK: Opening and leaving

  /// Reads what can be simulated from the bot at `url` and shows the chosen rules over the chosen
  /// days; `api` makes a client each time, as the sign-in's token changes.
  public func open(_ url: URL, _ api: @escaping @MainActor () -> APIClient) async {
    if source != url { reset() }
    source = url
    self.api = api
    await readCatalog()
    guard catalog != nil, !Task.isCancelled else { return }
    if unsaved {
      saveAgain()
    } else if run?.state != .done {
      calculate()
    } else {
      partChanged()
      if chart == nil { readDay() }
    }
  }

  /// Stops reading while the screens are away; the server goes on with the run.
  public func leave() {
    running?.cancel()
    readingDay?.cancel()
    readingStock?.cancel()
    settling?.cancel()
    if unsaved { Task { await keep() } }
    chart?.player.pause()
  }

  func reset() {
    [running, settling, readingDay, readingStock].forEach { $0?.cancel() }
    catalog = nil
    catalogFailure = nil
    setID = nil
    rules = nil
    (first, last, day) = (nil, nil, nil)
    unsaved = false
    forget()
  }

  /// Drops everything the rules and days on screen led to.
  func forget() {
    run = nil
    runFailure = nil
    trades = nil
    allTrades = false
    compared = [:]
  }

  func readCatalog() async {
    guard let api, let source else { return }
    do {
      let read = try await api().backtest()
      guard source == self.source, !Task.isCancelled else { return }
      take(read)
      catalogFailure = nil
    } catch {
      guard source == self.source, !ErrorText.keepsShown(catalog, after: error) else { return }
      catalogFailure = ErrorText.describe(error) ?? catalogFailure
    }
  }

  func take(_ read: BacktestV1) {
    catalog = read
    if first.map({ day in !read.days.contains { $0.day == day } }) ?? true
      || last.map({ day in !read.days.contains { $0.day == day } }) ?? true {
      let latest = read.days.suffix(Self.openingDays)
      first = latest.first?.day
      last = latest.last?.day
      day = latest.last?.day
    }
    if let kept = set?.rules {
      // Changed on another device: the figures of the old rules go.
      if !unsaved, rules?.rules != kept {
        rules = BacktestRules(kept)
        forget()
      }
      return
    }
    let usable = read.sets.first { $0.rules != nil }
    setID = usable?.id
    rules = usable?.rules.map(BacktestRules.init)
  }

  // MARK: Days

  /// The days of the chosen period there is history for, oldest first.
  public var days: [WireDate] {
    guard let first, let last else { return [] }
    return catalog?.days.map(\.day).filter { first <= $0 && $0 <= last } ?? []
  }

  /// Until when the bot's trading day refuses a new calculation; nil when it may start now.
  public var waitsUntil: Date? { (run?.availableAt ?? catalog?.availableAt)?.date }

  public func choose(from first: WireDate, to last: WireDate) {
    guard (first, last) != (self.first, self.last), first <= last else { return }
    self.first = first
    self.last = last
    if let day, first <= day, day <= last {} else { day = days.last }
    before = nil
    calculate()
  }

  public func choose(day: WireDate) {
    guard day != self.day else { return }
    self.day = day
    symbol = nil
    readDay()
  }

  /// The result of `day` under the rules on screen, once calculated.
  public func result(of day: WireDate) -> BacktestRunDayV1? { run?.days.first { $0.day == day } }
}
