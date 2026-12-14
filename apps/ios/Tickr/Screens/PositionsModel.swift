import Foundation
import Observation
import TickrDesign
import TickrKit

/// Marks of the open positions for the Positions tab: each one's bars of the status's session
/// where the Chart reads them too (`DayBars`: market data, else the capture), so both show one
/// price for one moment; read again every few seconds while the tab is on screen. The last price
/// and the results are the live bid of the bot's quotes (`LivePrice`) when there is one, so they
/// follow the market every second, not every captured bar. Display only: the bot never acts
/// on them. A position whose bars could not be read has marks from its live bid alone (no line,
/// no extremes), or none without a bid; never guessed ones.
@MainActor
@Observable
final class PositionsModel {
  /// Marks by symbol from the bars alone, for the positions whose bars could be read.
  private var barMarks: [String: PositionMarks] = [:]

  /// Marks by symbol at the live bid of the bot's quote stream where it has one
  /// (`AppModel.livePrice`): over the bars where they could be read, else from the bid alone, so
  /// a position's price and result never wait for its bars. A position with neither has none.
  var marks: [String: PositionMarks] {
    let app = Container.shared.appModel()
    var found = barMarks.reduce(into: [String: PositionMarks]()) { found, entry in
      found[entry.key] = entry.value.live(app.livePrice(entry.key))
    }
    for position in app.status?.positions ?? [] where found[position.symbol] == nil {
      guard let price = app.livePrice(position.symbol) else { continue }
      found[position.symbol] = PositionMarks(live: price, entry: position.entryPrice.value,
        stop: position.stop.price?.value, quantity: position.quantity.value)
    }
    return found
  }

  /// Each open position's unrealized result by symbol, at marks that are current on the bot's
  /// clock (`AppModel.isCurrent`): the figure its row shows, for today's result
  /// (`Board.todayResult`). A position without current marks is left out.
  var openResults: [String: Decimal] {
    let app = Container.shared.appModel()
    return marks.filter { app.isCurrent($0.value) }.mapValues(\.unrealized)
  }

  /// The bot's API at `url`, from the container, with the paired token only where it may go.
  private func client(_ url: URL) -> APIClient {
    Container.shared.apiClient(Container.shared.appModel().connection.endpoint(for: url))
  }

  /// When the last pass began, so the screens' loops together start one pass per reload interval
  /// (a pass that runs longer never blocks the next: a read that never answers holds only its own).
  private var loadedAt: ContinuousClock.Instant?

  /// Read the bars of every open position until cancelled, each pass by the status the app holds
  /// then. Every tab that shows positions (Home, Positions, Activity, Lab, all kept alive by the
  /// tab bar) runs this on the one shared model: a loop skips its turn when another loop's pass
  /// began within the reload interval, so the screens together read each position once per
  /// interval instead of once per screen, which queued the reads behind each other on the bot's
  /// socket.
  func follow(_ url: URL) async {
    while !Task.isCancelled {
      let due = loadedAt.map { ContinuousClock.now - $0 >= .seconds(ChartModel.liveReloadSeconds) } ?? true
      if due, let status = Container.shared.appModel().status { await load(url, status: status) }
      try? await Task.sleep(for: .seconds(ChartModel.liveReloadSeconds))
    }
  }

  /// Read the bars of every position in `status` once. Each position's marks show as soon as its
  /// read answers, so a slow read of one never holds back the line of another (a new position
  /// waited for every other position's read first); closed positions' marks go at the end.
  func load(_ url: URL, status: StatusV1) async {
    loadedAt = .now
    let day = WireDate(newYorkDateOf: status.writtenAt.date)
    for position in status.positions {
      // A failed read keeps the marks read before: the link going down shows the figures as of
      // then (`AppModel.pricesAt`), never "waits for bars" over a position it had bars for.
      guard let bars = try? await DayBars.read(client(url), symbol: position.symbol, day: day, today: day,
        waiting: .capture) else { continue }
      guard !Task.isCancelled else { return }
      show(PositionMarks(bars: bars.bars, entry: position.entryPrice.value, stop: position.stop.price?.value,
        quantity: position.quantity.value, openedAt: position.openedAt.date), for: position.symbol)
    }
    guard !Task.isCancelled else { return }
    let open = Set(status.positions.map(\.symbol))
    let kept = barMarks.filter { open.contains($0.key) }
    if kept.count != barMarks.count { RowMotion.run { barMarks = kept } }
  }

  /// A position whose bars arrive or go swaps its "waits for bars" note for the price line (or
  /// back), which changes its card's height: that glides with the cards below (`RowMotion`).
  /// New bars for a position that had a line show at once.
  private func show(_ marks: PositionMarks?, for symbol: String) {
    guard (marks == nil) != (barMarks[symbol] == nil) else {
      barMarks[symbol] = marks
      return
    }
    RowMotion.run { barMarks[symbol] = marks }
  }
}

extension PositionMarks {
  /// The last price with its kind: "bid 12.34" when live, else "last 12.34" (a bar's close).
  var priceText: LocalizedStringResource {
    isLive ? L10n.Positions.bid(Money.price(last)) : L10n.Positions.last(Money.price(last))
  }
}
