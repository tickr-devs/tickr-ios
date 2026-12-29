import Foundation
import Testing

@testable import TickrKit

@Suite("Symbols board")
struct SymbolsBoardTests {
  let symbols: SymbolsV1
  let movers: MoversV1

  init() throws {
    symbols = try Wire.decoder().decode(SymbolsV1.self, from: fixture("symbols-v1.json"))
    movers = try Wire.decoder().decode(MoversV1.self, from: fixture("movers-v1.json"))
  }

  @Test("Nine tabs: the eight stages in pipeline order, then the fast movers, each with its count")
  func tabs() {
    #expect(SymbolsTab.all.count == SymbolStage.allCases.count + 1)
    #expect(SymbolsTab.all.last == .fastMovers)
    #expect(SymbolsBoard.count(.stage(.screeners), symbols: symbols, movers: movers) == 412)
    #expect(SymbolsBoard.count(.stage(.quote), symbols: symbols, movers: movers) == 141)
    #expect(SymbolsBoard.count(.fastMovers, symbols: symbols, movers: movers) == 2)
    #expect(SymbolsBoard.count(.fastMovers, symbols: symbols, movers: nil) == nil)
    // A funnel stage opens its tab; reconcile has no symbols.
    #expect(SymbolsTab(PipelineStage.bars) == .stage(.bars))
    #expect(SymbolsTab(PipelineStage.reconcile) == nil)
  }

  @Test("A stage tab lists every symbol that got to it; the filters split passed and dropped there")
  func filters() {
    let rows = symbols.rows
    func names(_ stage: SymbolStage, _ filter: SymbolsFilter) -> [String] {
      SymbolsBoard.rows(rows, stage: stage, filter: filter, sort: .symbol).map(\.symbol)
    }
    #expect(names(.screeners, .all) == ["ABCD", "QRST", "SLOW", "SPY", "WXYZ"])
    #expect(names(.quote, .all) == ["ABCD", "QRST", "SLOW", "WXYZ"])
    #expect(names(.quote, .droppedHere) == ["WXYZ"])
    #expect(names(.quote, .passed) == ["ABCD", "QRST", "SLOW"])
    #expect(names(.universe, .droppedHere) == ["SPY"])
    #expect(names(.strategy, .droppedHere) == ["QRST"])
    #expect(names(.stop, .passed) == ["ABCD"])
    // A search keeps any symbol holding the text, in any case.
    #expect(SymbolsBoard.rows(rows, stage: .screeners, filter: .all, sort: .symbol, search: " s ").map(\.symbol)
      == ["QRST", "SLOW", "SPY"])
  }

  @Test("Sorts: furthest stage, screener rank and change put the missing last")
  func sorts() {
    let rows = symbols.rows
    func names(_ sort: SymbolsSort) -> [String] {
      SymbolsBoard.rows(rows, stage: .screeners, filter: .all, sort: sort).map(\.symbol)
    }
    #expect(names(.furthest) == ["ABCD", "QRST", "SLOW", "WXYZ", "SPY"])
    #expect(names(.rank) == ["SPY", "ABCD", "WXYZ", "QRST", "SLOW"])
    #expect(names(.change) == ["ABCD", "QRST", "SPY", "SLOW", "WXYZ"])
  }

  @Test("An outcome says where the symbol stopped and why, never a bare code")
  func outcomes() throws {
    let rows = Dictionary(uniqueKeysWithValues: symbols.rows.map { ($0.symbol, $0) })
    let abcd = try #require(rows["ABCD"])
    #expect(SymbolsBoard.outcome(abcd).tone == .passed)
    let wxyz = try #require(rows["WXYZ"])
    let spread = SymbolsBoard.checkText(try #require(wxyz.check))
    #expect(SymbolsBoard.outcome(wxyz).badge
      == String(localized: L10n.symbolsDropped(String(localized: SymbolStage.quote.title))))
    #expect(SymbolsBoard.outcome(wxyz).detail == spread)
    #expect(spread.contains("0.0031") && spread.contains("0.002"))
    // A failed check never reads as a comparison it failed.
    #expect(!spread.contains("0.0031 <= 0.002"))
    let spy = try #require(rows["SPY"])
    #expect(SymbolsBoard.reason(spy)
      == "\(String(localized: L10n.discoverySecurityTypeNotAllowed)) · ETF (needs COMMON_STOCK)")
    let slow = try #require(rows["SLOW"])
    #expect(SymbolsBoard.outcome(slow).tone == .notReached)
    // Why the pass stopped, in words: never the broker route's text.
    #expect(SymbolsBoard.reason(slow) == String(localized: L10n.notReachedDelayedData))
  }

  @Test("A cause code this app does not know reads as Other reason, never as the code")
  func unknownCauses() throws {
    let other = String(localized: L10n.reasonOther)
    // An older bot's not-reached cause, a newer discovery cause, a stop state from another release.
    let slow = try row("SLOW", cause: "BARS_BUDGET")
    #expect(SymbolsBoard.reason(slow) == other)
    let spy = try row("SPY", cause: "NEW_DISCOVERY_CAUSE")
    #expect(SymbolsBoard.reason(spy) == "\(other) · ETF (needs COMMON_STOCK)")
    let abcd = try row("ABCD", cause: "replaced_elsewhere")
    #expect(SymbolsBoard.reason(abcd) == other)
    for reason in [slow, spy, abcd].map(SymbolsBoard.reason) {
      #expect(!reason.contains("BARS_BUDGET") && !reason.contains("NEW_DISCOVERY_CAUSE")
        && !reason.contains("replaced_elsewhere"))
    }
  }

  /// `symbol` from the fixture with its cause set to `cause`.
  func row(_ symbol: String, cause: String) throws -> SymbolRowV1 {
    var document = try #require(try JSONSerialization.jsonObject(with: fixture("symbols-v1.json")) as? [String: Any])
    var rows = try #require(document["rows"] as? [[String: Any]])
    let index = try #require(rows.firstIndex { $0["symbol"] as? String == symbol })
    rows[index]["cause"] = cause
    document["rows"] = rows
    let data = try JSONSerialization.data(withJSONObject: document)
    return try #require(try Wire.decoder().decode(SymbolsV1.self, from: data).rows.first { $0.symbol == symbol })
  }

  @Test("The path passes every stage before where it stands, then marks it, then the rest ahead")
  func path() throws {
    let wxyz = try #require(symbols.rows.first { $0.symbol == "WXYZ" })
    let steps = SymbolsBoard.path(wxyz)
    #expect(steps.map(\.stage) == SymbolStage.allCases)
    #expect(steps[0].mark == .passed && steps[1].mark == .passed)
    #expect(steps[2].mark == .here(.dropped) && steps[2].detail != nil)
    #expect(steps[3...].allSatisfy { $0.mark == .ahead })
  }

  /// QRST from the fixture, its latest decision a WATCH at `decided` and its state at 15:00.
  func watched(decided: String) throws -> SymbolRowV1 {
    var document = try #require(try JSONSerialization.jsonObject(with: fixture("symbols-v1.json")) as? [String: Any])
    var rows = try #require(document["rows"] as? [[String: Any]])
    let index = try #require(rows.firstIndex { $0["symbol"] as? String == "QRST" })
    rows[index]["verdict"] = "WATCH"
    rows[index]["decided_at"] = decided
    document["rows"] = rows
    let data = try JSONSerialization.data(withJSONObject: document)
    return try #require(try Wire.decoder().decode(SymbolsV1.self, from: data).rows.first { $0.symbol == "QRST" })
  }

  @Test("A drop at a later pass is dated by that pass, never by when the stage was first passed")
  func watchOverAfterLaterDrop() throws {
    let earlier = try watched(decided: "2026-11-16T14:40:00.000Z")
    let here = try #require(SymbolsBoard.path(earlier).first { $0.stage == earlier.stage })
    #expect(SymbolsBoard.time(here, row: earlier) == earlier.at?.date)
    let passed = try #require(SymbolsBoard.path(earlier).first { $0.stage == .quote })
    #expect(SymbolsBoard.time(passed, row: earlier) == earlier.reached.first { $0.stage == .quote }?.at?.date)
  }

  @Test("A fast mover reads as the design writes it")
  func moverTexts() throws {
    let klmn = try #require(movers.movers.first)
    // One decimal separator in every region.
    #expect(SymbolsBoard.fixed(4.8, digits: 1) == "4.8")
    #expect(SymbolsBoard.volume(klmn) == String(localized: L10n.moverVolume(SymbolsBoard.fixed(13.3, digits: 1))))
    #expect(SymbolsBoard.move(klmn) == String(localized: L10n.moverMove("+" + SymbolsBoard.fixed(4.8, digits: 1))))
    let efgh = try #require(movers.movers.last)
    #expect(SymbolsBoard.move(efgh) == String(localized: L10n.moverMove(SymbolsBoard.fixed(-2.1, digits: 1))))
    #expect(SymbolsBoard.movers(movers.movers, search: "efg").map(\.symbol) == ["EFGH"])
    #expect(!SymbolsBoard.rules(try #require(movers.rules)).isEmpty)
  }

  @Test("A fast mover's row names the fired signal furthest past its rule, the first fired one without rules")
  func moverMainReason() throws {
    let klmn = try #require(movers.movers.first)
    let efgh = try #require(movers.movers.last)
    // The fixture's rules (5×, 2 ATR, 5×): KLMN 13.3 / 5 leads 4.8 / 2 and 9.1 / 5; EFGH 6.4 / 5 leads 2.1 / 2.
    #expect(SymbolsBoard.mainSignal(klmn, rules: movers.rules) == .volume)
    #expect(SymbolsBoard.mainSignal(efgh, rules: movers.rules) == .volume)
    #expect(SymbolsBoard.mainReason(klmn, rules: movers.rules) == SymbolsBoard.volume(klmn))
    // A stricter volume rule: the move leads, also a falling one (|−2.1| / 2).
    let strict = try Wire.decoder().decode(FastMoverRulesV1.self, from: Data("""
      {"lookback_bars": 10, "min_volume_ratio": "20", "min_move_atr": "2.0",
       "min_dollar_volume_ratio": "5.0", "min_bar_dollar_volume_usd": "250000"}
      """.utf8))
    #expect(SymbolsBoard.mainSignal(klmn, rules: strict) == .move)
    #expect(SymbolsBoard.mainSignal(efgh, rules: strict) == .move)
    #expect(SymbolsBoard.mainReason(efgh, rules: strict) == SymbolsBoard.move(efgh))
    // Without rules: the first signal the bot says fired.
    #expect(SymbolsBoard.mainSignal(efgh, rules: nil) == .volume)
  }

  @Test("The table sorts by a clicked column, missing values last; a second click turns it")
  func tableOrder() {
    let standard = SymbolsOrder.standard(.stage(.screeners))
    #expect(standard == SymbolsOrder(column: .stage, ascending: false))
    let byStage = SymbolsBoard.lines(.stage(.screeners), symbols: symbols, movers: movers, positions: [],
      query: SymbolsQuery(filter: .all, search: "", order: standard, live: { _ in nil }))
    #expect(byStage.first?.symbol == "ABCD")  // through the stop
    let byChange = standard.clicked(.change)
    #expect(byChange == SymbolsOrder(column: .change, ascending: false))
    let changes = SymbolsBoard.lines(.stage(.screeners), symbols: symbols, movers: movers, positions: [],
      query: SymbolsQuery(filter: .all, search: "", order: byChange, live: { _ in nil }))
    #expect(changes.first?.symbol == "ABCD")
    #expect(changes.last?.row?.changePct == nil)  // WXYZ has no change: last either way
    let turned = SymbolsBoard.lines(.stage(.screeners), symbols: symbols, movers: movers, positions: [],
      query: SymbolsQuery(filter: .all, search: "", order: byChange.clicked(.change), live: { _ in nil }))
    #expect(turned.last?.row?.changePct == nil)
    #expect(byChange.clicked(.symbol) == SymbolsOrder(column: .symbol, ascending: true))
  }

  /// The last pass has ABCD at 4.12, up 18.20 %, and QRST at 5.12, up 6.10 %. A bid of 9.00 puts the other one first.
  @Test("The price and the change sort by the live figures their cells show",
    arguments: [(SymbolsColumn.last, "ABCD", "QRST"), (.change, "QRST", "ABCD")])
  func liveOrder(_ column: SymbolsColumn, _ quoted: String, _ other: String) throws {
    let json = Data("""
      {"symbol": "\(quoted)", "bid": "9.00", "ask": "9.02", "quoted_at": "2026-11-16T15:35:06.120Z",
        "received_at": "2026-11-16T15:35:06.200Z"}
      """.utf8)
    let quote = try Wire.decoder().decode(LiveQuoteV1.self, from: json)
    let live = try #require(LivePrice(quote: quote, now: quote.quotedAt.date, maxAgeSeconds: 60))
    func order(_ prices: [String: LivePrice], ascending: Bool = false) -> [String] {
      SymbolsBoard.lines(.stage(.screeners), symbols: symbols, movers: movers, positions: [],
        query: SymbolsQuery(filter: .all, search: "", order: SymbolsOrder(column: column, ascending: ascending),
          live: { prices[$0] })).map(\.symbol).filter { [quoted, other].contains($0) }
    }
    #expect(order([:]) == [other, quoted])
    #expect(order([quoted: live]) == [quoted, other])
    #expect(order([quoted: live], ascending: true) == [other, quoted])
    #expect(SymbolsColumn.allCases.filter { SymbolsOrder(column: $0, ascending: false).followsLivePrices } == [.last, .change])
  }

  @Test("Fast movers: positions and watches without a bar are pinned on top; the rest by |ATR|")
  func fastMoverLines() {
    let lines = SymbolsBoard.lines(.fastMovers, symbols: symbols, movers: movers, positions: ["QRST"],
      query: SymbolsQuery(filter: .all, search: "", order: .standard(.fastMovers), live: { _ in nil }))
    #expect(lines.map(\.symbol) == ["QRST", "KLMN", "EFGH"])
    #expect(lines.first?.mover == nil && lines.first?.position == true)
  }

  @Test("Table cells read as the design writes them")
  func tableCells() throws {
    let klmn = try #require(movers.movers.first)
    #expect(SymbolsBoard.ratio(klmn.volumeRatio) == String(localized: L10n.symbolsRatio(SymbolsBoard.fixed(13.3, digits: 1))))
    let efgh = try #require(movers.movers.last)
    #expect(SymbolsBoard.atr(efgh.moveAtr).hasPrefix(SymbolsBoard.minus))
    let abcd = try #require(symbols.rows.first { $0.symbol == "ABCD" })
    #expect(abcd.reached.count == SymbolStage.allCases.count)
    #expect(abcd.checks.count == 2 && abcd.strategy != nil)
    #expect(SymbolsBoard.why(abcd) == nil)  // passed
    let qrst = try #require(symbols.rows.first { $0.symbol == "QRST" })
    #expect(SymbolsBoard.why(qrst) == SymbolsBoard.reason(qrst))
  }

  @Test("The day line measures against the previous close behind the price and its change")
  func dayLinePreviousClose() throws {
    let previous = SymbolDayLine.previousClose(price: try DecimalString("11"), changePct: try DecimalString("10"))
    #expect(previous == 10)
    #expect(SymbolDayLine.previousClose(price: nil, changePct: try DecimalString("10")) == nil)
    #expect(SymbolDayLine.previousClose(price: try DecimalString("11"), changePct: try DecimalString("-100")) == nil)
    let plotted = SymbolDayLine(closes: [10, 11], previousClose: 10).plotted
    #expect(plotted.closes == [10, 11] && plotted.previousClose == 10)
  }

  @Test("Every stage has the funnel's name; a bought symbol no longer held reads Sold, once that is known")
  func stageNames() throws {
    for stage in PipelineStage.allCases where stage != .reconcile {
      let symbolStage = try #require(SymbolStage(rawValue: stage.rawValue))
      #expect(String(localized: symbolStage.title) == String(localized: stage.title))
    }
    let row = try #require(symbols.rows.first { $0.symbol == "ABCD" })
    func title(_ held: Set<String>?) -> String? {
      SymbolsLine(symbol: "ABCD", row: row, mover: nil, positions: held).stageTitle.map { String(localized: $0) }
    }
    #expect(title(["ABCD"]) == String(localized: row.furthest.title))
    #expect(title(nil) == String(localized: row.furthest.title))
    #expect(title([]) == String(localized: L10n.symbolSold))
    #expect(SymbolsBoard.headline(row, sold: true).caption == String(localized: L10n.symbolSold))
  }

  @Test("A recorded day does not know what is held now, so none of its symbols reads Sold")
  func recordedDayHoldsNoGuess() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self, from: fixture("status-response-v1.json"))
    let status = try #require(response.status)
    #expect(SymbolsBoard.held(status, live: true) == Set(status.positions.map(\.symbol)))
    #expect(SymbolsBoard.held(nil, live: true) == nil)
    let recorded = SymbolsBoard.held(status, live: false)
    #expect(recorded == nil)
    let lines = SymbolsBoard.lines(.stage(.screeners), symbols: symbols, movers: movers, positions: recorded,
      query: SymbolsQuery(filter: .all, search: "", order: .standard(.stage(.screeners)), live: { _ in nil }))
    #expect(lines.contains { $0.row.map(SymbolsOutcome.init) == .passed })
    #expect(!lines.contains { $0.sold })
  }

  @Test("A symbol on the bot's quote stream shows its live bid and the change it makes; others the screener's")
  func livePrice() throws {
    let row = try #require(symbols.rows.first { $0.symbol == "ABCD" })
    let line = SymbolsLine(symbol: "ABCD", row: row, mover: nil, positions: [])
    let screener = SymbolsBoard.shown(line, live: nil)
    #expect(screener == SymbolsPrice(price: Decimal(string: "4.12"), changePct: Decimal(string: "18.20"), isLive: false))
    let quotes = try Wire.decoder().decode(QuotesResponseV1.self, from: fixture("quotes-response-v1.json"))
    let quote = try #require(quotes.quotes.quotes.first { $0.symbol == "ABCD" })
    let live = try #require(LivePrice(quote: quote, now: quote.quotedAt.date, maxAgeSeconds: 60))
    let shown = SymbolsBoard.shown(line, live: live)
    #expect(shown.isLive)
    #expect(shown.price == live.bid)
    // The previous close the screener implies (4.12 at +18.20%), measured to the live bid.
    let previous = try #require(SymbolDayLine.previousClose(price: row.price, changePct: row.changePct))
    #expect(shown.changePct == (live.bid - previous) / previous * SymbolDayLine.percent)
  }
}
