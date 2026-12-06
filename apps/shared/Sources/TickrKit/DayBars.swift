import Foundation

/// A symbol's bars of one New York day as every screen reads them: the Chart, the Overview's and
/// the Positions tab's position cards and the Symbols detail's price line. Rule: one source
/// of truth per value, so two screens never show two prices for one moment.
///
/// Today (the latest session) comes from market data: GET /chart, range 1d, every session, out of
/// the API's one cache per symbol and day, which every reader of the symbol shares (one provider
/// read per `[chart] live_ttl_seconds` whoever asks). A recorded day comes from the bot's capture
/// (GET /bars), the only record of it; so does today while market data is unavailable (503: the
/// chart is off or not ready), while the chart's request budget is spent (429), or before its 04:00
/// pre-market (the latest session is still the day before). A reader that needs a price now (the
/// position cards, `Waiting.capture`) also reads the capture while the market-data answer has no
/// candle yet (`pending` with nothing read): the chart's budget is a few reads a minute, fewer than
/// the open positions, and the bot captures every held symbol's bars as it evaluates them. Display
/// only: the bot never reads these.
public enum DayBars: Hashable, Sendable {
  /// Today from market data, in the asked interval.
  case marketData(ChartV1)
  /// A recorded day, or today without market data: the bot's captured M1 bars.
  case capture(BarsV1)

  /// HTTP statuses of GET /chart that leave today to the capture: 503 market data off or not
  /// ready, 429 the chart's request budget spent (docs/api.md).
  static let capturedStatuses: Set<Int> = [503, 429]

  /// What a reader gets while today's market-data answer has no candle yet (`pending`).
  public enum Waiting: Hashable, Sendable {
    /// The pending answer, so the Chart shows how far the read is and asks again when it says.
    case pending
    /// The capture, for a reader that shows a price now (a position card).
    case capture
  }

  /// The bars of `symbol` on `day`; `today` is the bot's New York date. `interval` is the
  /// candle length asked of market data (the capture is always one minute).
  public static func read(
    _ client: APIClient, symbol: String, day: WireDate, today: WireDate, interval: Timeframe = .m1,
    waiting: Waiting = .pending
  ) async throws -> DayBars {
    if day == today {
      do {
        let chart = try await client.chart(symbol: symbol, interval: interval, range: .oneDay)
        let waits = chart.bars.isEmpty && chart.pending != nil
        if chart.holdsSession(of: day), !(waits && waiting == .capture) { return .marketData(chart) }
      } catch APIError.refused(let status, _, _) where capturedStatuses.contains(status) {
        // Market data is off, not ready or out of budget: the capture below.
      } catch APIError.limited {
        // The chart's budget is spent (429 with Retry-After): the capture below.
      }
    }
    return .capture(try await client.bars(symbol: symbol, day: day))
  }

  /// The bars oldest first, as one-minute bars or the asked interval's candles.
  public var bars: [BarV1] {
    switch self {
    case .marketData(let chart):
      chart.bars.map { BarV1(start: $0.start, open: $0.open, high: $0.high, low: $0.low, close: $0.close, volume: $0.volume) }
    case .capture(let captured): captured.bars
    }
  }

  /// Start of the newest bar.
  public var newestStart: Date? {
    switch self {
    case .marketData(let chart): chart.bars.last?.start.date
    case .capture(let captured): captured.bars.last?.start.date
    }
  }

  /// What the answer still waits for while the chart's budget fills it; nil when complete.
  public var pending: ChartPendingV1? {
    if case .marketData(let chart) = self { return chart.pending }
    return nil
  }
}
