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

  /// The rules and the days a run was asked for.
  struct Question: Equatable {
    let rules: BacktestRules
    let first: WireDate
    let last: WireDate

    static func == (one: Question, other: Question) -> Bool {
      (one.first, one.last) == (other.first, other.last) && one.rules.matches(other.rules)
    }
  }

  /// A read of a day: with a result of run `key`, or before the run reached the day.
  struct DayRead: Equatable {
    let day: WireDate
    let key: String?
    let counted: Bool
  }

  /// Seconds between two reads of a run.
  static let runSeconds = 1.0
  /// Seconds before a read is tried again after the link failed.
  static let linkSeconds = 2.0
  /// How long a change of a rule waits for the next one before it is saved and calculated.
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

  /// Changed by `show(day:)` alone, so nothing of one day stands under another.
  public internal(set) var day: WireDate?
  public internal(set) var stocks: BacktestDayV1?
  public internal(set) var stocksFailure: String?
  public var filter = Filter.bought
  public internal(set) var symbol: String?
  public var chart: BacktestChart?
  public internal(set) var chartFailure: String?

  public internal(set) var order = BacktestOrder.best
  public internal(set) var trades: BacktestTradesV1?
  /// Why the trades could not be read.
  public internal(set) var tradesFailure: String?
  public internal(set) var allTrades = false
  /// The other sets' results over the same days, by set, as far as they are calculated.
  public internal(set) var compared: [String: BacktestRunV1] = [:]

  /// How much of the day a chart opens with; a layout sets its own as it comes on screen.
  @ObservationIgnored public var width: BacktestChart.Width
  @ObservationIgnored var api: (@MainActor () -> APIClient)?
  @ObservationIgnored var source: URL?
  @ObservationIgnored let pause: @Sendable (Double) async throws -> Void
  /// Counts the bots opened: an answer of an earlier one is dropped.
  @ObservationIgnored var visit = 0
  /// No screen is open: nothing is calculated or read until the next `open`.
  @ObservationIgnored var away = true
  /// What `run` answers. The result is good only while it equals `question`.
  @ObservationIgnored var asked: Question?
  /// The work in hand: the run, a settling change, the day, the stock, the trades, the other sets.
  @ObservationIgnored var running: Task<Void, Never>?
  @ObservationIgnored var settling: Task<Void, Never>?
  @ObservationIgnored var readingDay: Task<Void, Never>?
  /// What `readingDay` reads; nil once it is here.
  @ObservationIgnored var dayRead: DayRead?
  @ObservationIgnored var readingStock: Task<Void, Never>?
  @ObservationIgnored var readingTrades: Task<Void, Never>?
  @ObservationIgnored var comparing: Task<Void, Never>?
  /// The last write in the queue; a write is never cut off, so no second copy of a set appears.
  @ObservationIgnored var writing: Task<Void, Never>?
  /// The rules changed and are not saved yet.
  public internal(set) var unsaved = false
  /// Counts the changes, to see one made while an earlier one was being saved.
  @ObservationIgnored var edits = 0
  /// Counts the changes the bot refused, which are gone.
  @ObservationIgnored var lost = 0
  /// When the rules on screen were last saved: a change goes over that version only.
  @ObservationIgnored var savedAt: WireTime?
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

  /// Reads what can be backtested from the bot at `url` and shows the chosen rules over the chosen
  /// days; `api` makes a client each time, as the sign-in's token changes.
  public func open(_ url: URL, _ api: @escaping @MainActor () -> APIClient) async {
    if source != url { reset() }
    source = url
    self.api = api
    away = false
    await readCatalog()
    guard catalog != nil, !Task.isCancelled else { return }
    if unsaved { saveAgain() } else { refresh() }
  }

  /// Stops reading while the screens are away; the server goes on with the run.
  public func leave() {
    away = true
    stopReading()
    settling?.cancel()
    if unsaved { Task { await keep() } }
    chart?.player.pause()
  }

  private func stopReading() {
    stopRun()
    stopDay()
    [readingStock, readingTrades, comparing].forEach { $0?.cancel() }
  }

  func stopRun() {
    running?.cancel()
    running = nil
    starting = false
  }

  /// Another bot: nothing of the one before stays.
  private func reset() {
    visit += 1
    stopReading()
    settling?.cancel()
    writing = nil
    catalog = nil
    catalogFailure = nil
    setID = nil
    rules = nil
    savedAt = nil
    (first, last) = (nil, nil)
    show(day: nil)
    unsaved = false
    before = nil
    saveFailure = nil
    copied = nil
    forget()
  }

  /// Drops everything a run led to.
  func forget() {
    readingTrades?.cancel()
    comparing?.cancel()
    asked = nil
    run = nil
    runFailure = nil
    trades = nil
    tradesFailure = nil
    allTrades = false
    compared = [:]
  }

  /// The rules and days on screen.
  var question: Question? {
    guard let rules, let first, let last else { return nil }
    return Question(rules: rules, first: first, last: last)
  }

  /// Brings what is shown up to the rules and days on screen: every change of them ends here. A
  /// change not saved yet waits for its save, and a day without stocks is read meanwhile.
  func refresh() {
    guard !away else { return }
    guard !unsaved else {
      if stocks == nil { readDay() }
      return
    }
    guard asked == question, running != nil || run?.state == .done else { return calculate() }
    readMissing()
    readResult()
  }

  /// The answer of a read. While the link is down it is tried again, after `failed` cleared what
  /// must not stay; the header says that the link is down.
  func answer<T: Sendable>(
    failed: () -> Void = {}, _ read: (APIClient) async throws -> T
  ) async throws -> T {
    while let api {
      do {
        let found = try await read(api())
        try Task.checkCancellation()
        return found
      } catch where ErrorText.isLinkFailure(error) {
        try Task.checkCancellation()
        failed()
        try await pause(Self.linkSeconds)
      }
    }
    throw CancellationError()
  }

  func readCatalog() async {
    guard let api else { return }
    let visit = visit
    do {
      let read = try await api().backtest()
      guard visit == self.visit else { return }
      take(read)
      catalogFailure = nil
    } catch {
      guard visit == self.visit, !ErrorText.keepsShown(catalog, after: error) else { return }
      catalogFailure = ErrorText.describe(error) ?? catalogFailure
    }
  }

  /// What the bot has now, also after a set was changed or deleted on another device.
  func take(_ read: BacktestV1) {
    let old = Dictionary(sets.map { ($0.id, $0.rules) }) { first, _ in first }
    catalog = read
    let kept = Dictionary(read.sets.map { ($0.id, $0.rules) }) { first, _ in first }
    compared = compared.filter { id, _ in kept[id] != nil && kept[id] == old[id] }
    takeDays(read)
    guard let set, let rules = set.rules else { return takeFirstSet(read) }
    guard !unsaved else { return }
    savedAt = set.savedAt
    if self.rules?.rules != rules { self.rules = BacktestRules(rules) }
  }

  private func takeDays(_ read: BacktestV1) {
    let days = Set(read.days.map(\.day))
    if let first, let last, days.contains(first), days.contains(last) { return }
    let latest = read.days.suffix(Self.openingDays)
    first = latest.first?.day
    last = latest.last?.day
    show(day: last)
  }

  /// The chosen set is gone, or none was chosen yet.
  private func takeFirstSet(_ read: BacktestV1) {
    if unsaved {
      saveFailure = String(localized: L10n.proseReasonBacktestSetMissing)
      dropChange()
    }
    before = nil
    let usable = read.sets.first { $0.rules != nil }
    setID = usable?.id
    savedAt = usable?.savedAt
    rules = usable?.rules.map(BacktestRules.init)
  }

  // MARK: Days

  /// The days of the chosen period there is history for, oldest first.
  public var days: [WireDate] {
    guard let first, let last else { return [] }
    return catalog?.days.map(\.day).filter { first <= $0 && $0 <= last } ?? []
  }

  /// Until when the bot's trading day refuses a new calculation; nil when it may start at `now`.
  public func waitsUntil(now: Date) -> Date? {
    (run?.availableAt ?? catalog?.availableAt).map(\.date).flatMap { $0 > now ? $0 : nil }
  }

  public func choose(from first: WireDate, to last: WireDate) {
    guard (first, last) != (self.first, self.last), first <= last else { return }
    self.first = first
    self.last = last
    if let day, first <= day, day <= last {} else { show(day: days.last) }
    before = nil
    refresh()
  }

  public func choose(day: WireDate) {
    guard day != self.day else { return }
    show(day: day)
    readDay()
  }

  /// Puts `day` on screen, empty until it is read.
  func show(day: WireDate?) {
    guard day != self.day else { return }
    self.day = day
    stopDay()
    readingStock?.cancel()
    stocks = nil
    stocksFailure = nil
    symbol = nil
    chart = nil
    chartFailure = nil
    opening = nil
  }

  /// The result of `day` under the rules on screen, once calculated.
  public func result(of day: WireDate) -> BacktestRunDayV1? { run?.days.first { $0.day == day } }
}
