import Foundation

extension BacktestModel {
  // MARK: One day and one stock

  /// Reads the day, and the stock on screen after it. A read of the same in hand goes on: each poll
  /// of a run asks for the day until it is here.
  func readDay() {
    guard let day, !away else { return }
    let key = run?.key
    let counted = isCounted(day)
    let wanted = DayRead(day: day, key: key, counted: counted)
    guard wanted != dayRead else { return }
    stopDay()
    dayRead = wanted
    readingDay = Task {
      do {
        let read = try await answer(failed: { dropStocks(unless: key) }, { try await $0.backtestDay(day, key: key) })
        dayRead = nil
        stocks = read
        stocksFailure = nil
        if symbol.map({ symbol in read.stocks.contains { $0.symbol == symbol } }) != true {
          symbol = (listed.first ?? read.stocks.first)?.symbol
        }
        // The run reached the day while it was being read.
        if !read.counted, !counted, isCounted(day) { readDay() } else { readStock() }
      } catch {
        guard !Task.isCancelled else { return }
        dayRead = nil
        stocks = nil
        stocksFailure = ErrorText.describe(error)
      }
    }
  }

  func stopDay() {
    readingDay?.cancel()
    dayRead = nil
  }

  /// Reads the day again unless the list and the chart on screen are of this run.
  func readMissing() {
    guard let day else { return }
    let key = run?.key
    if stocks?.key != key || stocks == nil || stocks?.counted != isCounted(day) || chart?.stock.source.key != key {
      readDay()
    }
  }

  /// Whether the run has a result for `day`.
  func isCounted(_ day: WireDate) -> Bool { result(of: day) != nil }

  private func dropStocks(unless key: String?) {
    if stocks?.key != key { stocks = nil }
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
    opening = nil
    readStock()
  }

  /// Opens a trade of the result list on its day's chart.
  public func open(_ trade: BacktestTradeV1) {
    part = .day
    filter = .bought
    show(day: trade.day)
    symbol = trade.symbol
    opening = trade
    if stocks == nil { readDay() } else { readStock() }
  }

  private func readStock() {
    guard let symbol, let day, let rules, !away else { return }
    readingStock?.cancel()
    let key = run?.key
    // Another stock's chart is never shown under this one's name.
    if chart?.stock.source.symbol != symbol { chart = nil }
    chartFailure = nil
    let used = run?.rules.map(BacktestRules.init) ?? rules
    readingStock = Task {
      do {
        let read = try await answer(failed: { dropChart(unless: key) },
          { try await $0.backtestStock(symbol, day: day, key: key) })
        show(BacktestStock(read, rules: used))
      } catch {
        guard !Task.isCancelled else { return }
        chart = nil
        chartFailure = ErrorText.describe(error)
      }
    }
  }

  private func dropChart(unless key: String?) {
    if chart?.stock.source.key != key { chart = nil }
  }

  private func show(_ stock: BacktestStock?) {
    guard let stock else {
      chart = nil
      return
    }
    if stock != chart?.stock {
      var new = BacktestChart(stock, width: width)
      if let signal = chart?.signal { new.choose(signal) }
      chart = new
    }
    if let opening, let place = stock.source.trades.firstIndex(where: { $0.boughtAt == opening.boughtAt }) {
      chart?.chooseTrade(place)
    }
    opening = nil
  }
}
