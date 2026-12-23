import Foundation
import Synchronization

/// Keeps every screen from asking GET /chart again while the bot's market data refuses it.
/// A 503 (market data off or not ready) or a 429 (the chart's request budget is spent) holds
/// GET /chart at that bot's address until the bot's `Retry-After` (at most
/// `ReadFailure.longestWaitSeconds`), else for a wait that doubles with each refusal: the screens get
/// the same refusal without a request, so they show and fall back exactly as they did (the position
/// cards and today's chart read the capture, GET /bars).
/// The first answer after the wait ends it. One per app run (`Container.marketDataWait`), shared
/// by the Chart, the position cards and the Symbols detail, which all read the same symbols.
public final class MarketDataWait: Sendable {
  /// The first wait after a refusal without `Retry-After`, in seconds: the bot keeps a day still
  /// in progress for `[chart] live_ttl_seconds` (30) before it reads market data again, so an
  /// earlier read can bring nothing new.
  static let firstWait: TimeInterval = 30
  /// The longest wait, in seconds: four doublings of `firstWait`, so once the bot's market data
  /// comes back every screen uses it again within four minutes.
  static let longestWait: TimeInterval = 240
  /// How much longer each wait is than the one before.
  static let growth: TimeInterval = 2
  /// The statuses that hold GET /chart: 503 market data off or not ready, 429 budget spent.
  static let holdingStatuses: Set<Int> = [503, 429]

  private struct Hold {
    let until: Date
    let wait: TimeInterval
    let refusal: APIError
  }

  private let holds = Mutex<[URL: Hold]>([:])

  public init() {}

  /// The refusal to give instead of a request to `address` at `now`; nil when it may ask.
  public func held(_ address: URL, now: Date) -> APIError? {
    holds.withLock { holds in
      guard let hold = holds[address], now < hold.until else { return nil }
      return hold.refusal
    }
  }

  /// `address` refused GET /chart with `refusal` at `now`. A refusal that does not hold the chart
  /// changes nothing; refusals of reads sent together count once.
  public func refused(_ address: URL, _ refusal: APIError, now: Date) {
    guard let asked = Self.retryAfter(refusal) else { return }
    holds.withLock { holds in
      let last = holds[address]
      if let last, now < last.until { return }
      let capped = asked.map { min($0, TimeInterval(ReadFailure.longestWaitSeconds)) }
      let wait = capped ?? last.map { min($0.wait * Self.growth, Self.longestWait) } ?? Self.firstWait
      holds[address] = Hold(until: now.addingTimeInterval(wait), wait: wait, refusal: refusal)
    }
  }

  /// `address` answered GET /chart: the next refusal starts from the first wait again.
  public func answered(_ address: URL) {
    _ = holds.withLock { $0.removeValue(forKey: address) }
  }

  /// Whether `refusal` holds the chart: nil when it does not, else the wait the bot asked for
  /// (nil inside when it named none).
  static func retryAfter(_ refusal: APIError) -> TimeInterval?? {
    switch refusal {
    case .limited(_, let seconds): .some(TimeInterval(seconds))
    case .refused(let status, _, _) where holdingStatuses.contains(status): .some(nil)
    default: nil
    }
  }
}

extension APIClient {
  /// Candles of any US stock from market data, `interval` long over `range`, oldest first. While
  /// the bot's market data refuses (503, 429), the refusal is given again without a request until
  /// its wait ends (`MarketDataWait`).
  /// With `before`, the page of `range` that ends before that New York date (chart-v1's
  /// `next_before` of the newer page).
  public func chart(
    symbol: String, interval: Timeframe, range: ChartRange, before: WireDate? = nil
  ) async throws -> ChartV1 {
    let wait = Container.shared.marketDataWait()
    let now = Container.shared.now()
    if let held = wait.held(baseURL, now: now()) { throw held }
    var query = [(Self.symbolQuery, symbol), (Self.intervalQuery, interval.rawValue), (Self.rangeQuery, range.rawValue)]
    if let before { query.append((Self.beforeQuery, before.text)) }
    do {
      let chart: ChartV1 = try await perform(request(path: Self.chartPath, query: query, body: nil), expect: Self.ok)
      wait.answered(baseURL)
      return chart
    } catch let refusal as APIError {
      wait.refused(baseURL, refusal, now: now())
      throw refusal
    }
  }
}
