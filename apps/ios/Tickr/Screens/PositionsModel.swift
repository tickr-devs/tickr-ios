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
  /// a position's price and result never wait for its bars. A position with neither has none. The
  /// shares, the entry and the stop are always the current status's: the bars are read only now
  /// and then, and a sale in parts between two reads changes the result at once.
  var marks: [String: PositionMarks] {
    let app = Container.shared.appModel()
    var found: [String: PositionMarks] = [:]
    for position in app.status?.positions ?? [] {
      let price = app.livePrice(position.symbol)
      let entry = position.entryPrice.value, stop = position.stop.price?.value, quantity = position.quantity.value
      if let bars = barMarks[position.symbol] {
        found[position.symbol] = bars.held(entry: entry, stop: stop, quantity: quantity).live(price)
      } else if let price {
        found[position.symbol] = PositionMarks(live: price, entry: entry, stop: stop, quantity: quantity)
      }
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

  /// Read the bars of every open position until cancelled, each pass by the status the app holds
  /// then (a loop never works from the positions it began with).
  func follow(_ url: URL) async {
    while !Task.isCancelled {
      if let status = Container.shared.appModel().status { await load(url, status: status) }
      try? await Task.sleep(for: .seconds(ChartModel.liveReloadSeconds))
    }
  }

  /// Read the bars of every position in `status` once, all at the same time, each position's
  /// marks showing as soon as its own read answers: a slow read holds back only its own line,
  /// never a new position's. Closed positions' marks go at the end.
  func load(_ url: URL, status: StatusV1) async {
    let day = WireDate(newYorkDateOf: status.writtenAt.date)
    let client = client(url)
    await withTaskGroup(of: (Position, DayBars?).self) { group in
      for position in status.positions {
        group.addTask {
          (position, try? await DayBars.read(client, symbol: position.symbol, day: day, today: day))
        }
      }
      for await (position, bars) in group {
        // A failed read keeps the marks read before: the link going down shows the figures as
        // of then (`AppModel.pricesAt`), never "waits for bars" over a position it had bars for.
        guard let bars, !Task.isCancelled else { continue }
        show(PositionMarks(bars: bars.bars, entry: position.entryPrice.value, stop: position.stop.price?.value,
          quantity: position.quantity.value, openedAt: position.openedAt.date), for: position.symbol)
      }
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

/// When a screen restarts `PositionsModel.follow`: another bot, a new session, or another set of
/// open positions. One key for every screen, so each shows a new position's price as soon as the others.
struct PriceFollowKey: Hashable {
  let url: URL?
  let day: WireDate?
  /// The open positions' symbols: a position opening or closing restarts the reads, a status
  /// that only updates a position (its stop, its entry) does not, or a slow read never finished.
  let positions: [String]

  @MainActor init(_ model: AppModel) {
    url = model.connection.url
    day = model.status.map { WireDate(newYorkDateOf: $0.writtenAt.date) }
    positions = model.status?.positions.map(\.symbol) ?? []
  }
}
