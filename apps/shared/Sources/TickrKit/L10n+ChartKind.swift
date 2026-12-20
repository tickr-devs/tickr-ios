import Foundation

/// Texts of the chart-type choice (`ChartKindSheet`).
public enum ChartKindWords {
  static var bundle: LocalizedStringResource.BundleDescription { L10n.bundle }

  /// The choice's title, and the name of the button that opens it.
  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.chartKind.title", defaultValue: "Chart type", bundle: bundle)
  }
  static var line: LocalizedStringResource {
    LocalizedStringResource("kit.chartKind.line", defaultValue: "Line", bundle: bundle)
  }
  static var area: LocalizedStringResource {
    LocalizedStringResource("kit.chartKind.area", defaultValue: "Area", bundle: bundle)
  }
  static var baseline: LocalizedStringResource {
    LocalizedStringResource("kit.chartKind.baseline", defaultValue: "Baseline", bundle: bundle)
  }
  static var candles: LocalizedStringResource {
    LocalizedStringResource("kit.chartKind.candles", defaultValue: "Candle", bundle: bundle)
  }
  static var hollowCandles: LocalizedStringResource {
    LocalizedStringResource("kit.chartKind.hollowCandles", defaultValue: "Hollow candle", bundle: bundle)
  }
  static var heikinAshi: LocalizedStringResource {
    LocalizedStringResource("kit.chartKind.heikinAshi", defaultValue: "Heikin Ashi", bundle: bundle)
  }
  static var bars: LocalizedStringResource {
    LocalizedStringResource("kit.chartKind.bars", defaultValue: "Bar", bundle: bundle)
  }
  static var coloredBars: LocalizedStringResource {
    LocalizedStringResource("kit.chartKind.coloredBars", defaultValue: "Colored bar", bundle: bundle)
  }
}
