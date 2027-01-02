import Foundation

extension BacktestModel {
  // MARK: One day and one stock

  func readDay() {
    guard let day, let api, let source else { return }
    readingDay?.cancel()
    let key = run?.key
    if stocks?.day != day { stocks = nil; stocksFailure = nil }
    readingDay = Task {
      do {
        let read = try await api().backtestDay(day, key: key)
        guard !Task.isCancelled, source == self.source, day == self.day else { return }
        stocks = read
        stocksFailure = nil
        let shown = listed
        if symbol.map({ symbol in read.stocks.contains { $0.symbol == symbol } }) != true {
          symbol = (shown.first ?? read.stocks.first)?.symbol
        }
        readStock()
      } catch {
        guard !Task.isCancelled, source == self.source, !ErrorText.keepsShown(stocks, after: error) else { return }
        stocks = nil
        stocksFailure = ErrorText.describe(error) ?? stocksFailure
      }
    }
  }

  /// The stocks of the day under `filter`, in its order.
  public var listed: [BacktestStockRowV1] { stocks.map { Self.listed($0, filter) } ?? [] }

  static func listed(_ day: BacktestDayV1, _ filter: Filter) -> [BacktestStockRowV1] {
    switch filter {
    case .bought:
      day.stocks.filter { $0.netUsd != nil }.sorted { ($0.netUsd?.value ?? 0) > ($1.netUsd?.value ?? 0) }
    case .gainers: day.stocks.filter { $0.changePercent.value > 0 }
    case .losers: day.stocks.filter { $0.changePercent.value < 0 }.reversed()
    case .all: day.stocks
    }
  }

  public func count(_ filter: Filter) -> Int { stocks.map { Self.listed($0, filter).count } ?? 0 }

  public func choose(symbol: String) {
    guard symbol != self.symbol || chart == nil else { return }
    self.symbol = symbol
    readStock()
  }

  /// Opens a trade of the result list on its day's chart.
  public func open(_ trade: BacktestTradeV1) {
    part = .day
    filter = .bought
    opening = trade
    if day == trade.day, stocks != nil {
      symbol = trade.symbol
      readStock()
    } else {
      day = trade.day
      symbol = trade.symbol
      readDay()
    }
  }

  private func readStock() {
    guard let symbol, let day, let rules, let api, let source else { return }
    readingStock?.cancel()
    let key = run?.key
    // Another stock's chart is never shown under this one's name.
    if chart?.stock.source.symbol != symbol || chart?.stock.source.day != day { chart = nil }
    chartFailure = nil
    let used = run?.rules.map(BacktestRules.init) ?? rules
    readingStock = Task {
      do {
        let read = try await api().backtestStock(symbol, day: day, key: key)
        guard !Task.isCancelled, source == self.source, symbol == self.symbol, day == self.day else { return }
        show(BacktestStock(read, rules: used))
      } catch {
        guard !Task.isCancelled, source == self.source, !ErrorText.keepsShown(chart, after: error) else { return }
        chart = nil
        chartFailure = ErrorText.describe(error) ?? chartFailure
      }
    }
  }

  private func show(_ stock: BacktestStock?) {
    guard let stock else {
      chart = nil
      return
    }
    guard stock != chart?.stock else { return }
    var new = BacktestChart(stock, width: width)
    if let signal = chart?.signal, chart?.stock.source.symbol == stock.source.symbol { new.choose(signal) }
    if let opening, let place = stock.source.trades.firstIndex(where: { $0.boughtAt == opening.boughtAt }) {
      new.chooseTrade(place)
    }
    opening = nil
    chart = new
  }
}
