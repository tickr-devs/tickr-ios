import Foundation

/// The symbol a chart shows, and the bot and day it was shown for.
public struct ChartSymbol: Equatable, Sendable {
  /// Where the day was read from: another bot's day of the same date is another day.
  public let endpoint: APIClient.Endpoint
  public let day: WireDate
  public let symbol: String

  public init(endpoint: APIClient.Endpoint, day: WireDate, symbol: String) {
    self.endpoint = endpoint
    self.day = day
    self.symbol = symbol
  }

  /// The symbol to show: the `picked` one while one of the `sources` has it, else the `kept` one
  /// while its bot and day are shown (a sold position or a candidate the screeners dropped leaves
  /// the lists, and the chart being read must not turn into another symbol's), else the first the
  /// sources have. Each source is read only when the ones before it did not answer: together they
  /// may hold well over a thousand symbols, and the chart asks many times per update.
  public static func shown(
    picked: String, kept: ChartSymbol?, endpoint: APIClient.Endpoint, day: WireDate, sources: [() -> [String]]
  ) -> String? {
    if !picked.isEmpty, sources.contains(where: { $0().contains(picked) }) { return picked }
    if let kept, kept.endpoint == endpoint, kept.day == day { return kept.symbol }
    return sources.lazy.compactMap { $0().first }.first
  }

  /// What to keep of the symbol shown: nothing until the day's documents are `read`, for the first
  /// symbol before that is a guess.
  public static func settled(_ symbol: String?, endpoint: APIClient.Endpoint, day: WireDate, read: Bool) -> ChartSymbol? {
    guard read, let symbol else { return nil }
    return ChartSymbol(endpoint: endpoint, day: day, symbol: symbol)
  }
}
