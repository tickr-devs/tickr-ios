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

  /// The tool's cell.
  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.comparison.title", defaultValue: "Compare", bundle: bundle)
  }
  public static var choose: LocalizedStringResource {
    LocalizedStringResource("kit.comparison.choose", defaultValue: "Compare with", bundle: bundle)
  }
  public static var hint: LocalizedStringResource {
    LocalizedStringResource("kit.comparison.hint",
      defaultValue: "Each line starts at zero at the left edge, so different prices can be compared.", bundle: bundle)
  }
  /// Under the chips once every comparison colour is taken.
  public static var full: LocalizedStringResource {
    LocalizedStringResource("kit.comparison.full",
      defaultValue: "No more lines fit. Turn one off to add another.", bundle: bundle)
  }
  public static var none: LocalizedStringResource {
    LocalizedStringResource("kit.comparison.none", defaultValue: "There is no other symbol with candles here.", bundle: bundle)
  }
  /// A chosen symbol without candles, with its read's cause.
  public static func unread(_ symbol: String, _ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.comparison.unread", defaultValue: "\(symbol) could not be read: \(cause)", bundle: bundle)
  }
  /// A compared symbol's name in the chart's legend.
  public static func symbol(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.comparison.symbol", defaultValue: "\(symbol)", bundle: bundle)
  }
}
