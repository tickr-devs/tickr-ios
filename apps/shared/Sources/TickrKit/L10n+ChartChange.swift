import Foundation

/// The time the Chart's percent covers, shared by both apps, in English with their Spanish
/// translation in Resources/Localizable.xcstrings (docs/design-system.md, rule 2).
extension L10n {
  /// The change from the previous close: "−2.00% today".
  public static var chartChangeToday: LocalizedStringResource {
    LocalizedStringResource("kit.chart.change.today", defaultValue: "today", bundle: bundle)
  }
  /// The change from the first shown candle, by its day or time: "+25.96% since Jun 22".
  static func chartChangeSince(_ start: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.chart.change.since", defaultValue: "since \(start)", bundle: bundle)
  }
}
