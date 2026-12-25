import Foundation

/// Texts of the comparison of symbols on the chart.
public enum ComparisonWords {
  static var bundle: LocalizedStringResource.BundleDescription { L10n.bundle }

  /// Why a compared symbol has no candles on a day the bot kept none of it.
  static var notRecorded: LocalizedStringResource {
    LocalizedStringResource("kit.comparison.notRecorded",
      defaultValue: "No candles were recorded for this symbol on this day.", bundle: bundle)
  }
  /// Why it has none when market data answers without candles and without a cause.
  static var noCandles: LocalizedStringResource {
    LocalizedStringResource("kit.comparison.noCandles",
      defaultValue: "Market data has no candles for this symbol and range.", bundle: bundle)
  }
}
