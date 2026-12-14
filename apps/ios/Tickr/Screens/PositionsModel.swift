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

  /// Read the bars of every open position until cancelled, each pass by the status the app holds
  /// then. Every tab that shows positions runs this on the one shared model, and a tab out of
  /// sight may keep its loop from before a position opened: a loop that kept the status it began
  /// with wrote the marks without the new position every pass, so its card stayed grey.
  func follow(_ url: URL) async {
    while !Task.isCancelled {
      if let status = Container.shared.appModel().status { await load(url, status: status) }
      try? await Task.sleep(for: .seconds(ChartModel.liveReloadSeconds))
    }
  }

  /// Read the bars of every position in `status` once.
  func load(_ url: URL, status: StatusV1) async {
    let day = WireDate(newYorkDateOf: status.writtenAt.date)
    var read: [String: PositionMarks] = [:]
    for position in status.positions {
      guard let bars = try? await DayBars.read(client(url), symbol: position.symbol, day: day, today: day,
        waiting: .capture) else {
        // A failed read keeps the marks read before: the link going down shows the figures as
        // of then (`AppModel.pricesAt`), never "waits for bars" over a position it had bars for.
        read[position.symbol] = barMarks[position.symbol]
        continue
      }
      read[position.symbol] = PositionMarks(bars: bars.bars, entry: position.entryPrice.value,
        stop: position.stop.price?.value, quantity: position.quantity.value, openedAt: position.openedAt.date)
    }
    guard !Task.isCancelled else { return }
    // A position whose bars arrive or go swaps its "waits for bars" note for the price line (or
    // back), which changes its card's height: that glides with the cards below (`RowMotion`).
    // New bars for the same positions show at once.
    guard Set(read.keys) != Set(barMarks.keys) else {
      barMarks = read
      return
    }
    RowMotion.run { barMarks = read }
  }
}

extension PositionMarks {
  /// The last price with its kind: "bid 12.34" when live, else "last 12.34" (a bar's close).
  var priceText: LocalizedStringResource {
    isLive ? L10n.Positions.bid(Money.price(last)) : L10n.Positions.last(Money.price(last))
  }
}
