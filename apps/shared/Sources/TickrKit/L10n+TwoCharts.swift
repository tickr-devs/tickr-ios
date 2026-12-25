import Foundation

/// Texts of the second chart beside the first.
public enum TwoChartsWords {
  static var bundle: LocalizedStringResource.BundleDescription { L10n.bundle }

  /// The tool's cell.
  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.twoCharts.title", defaultValue: "Two charts", bundle: bundle)
  }
  public static var close: LocalizedStringResource {
    LocalizedStringResource("kit.twoCharts.close", defaultValue: "Close the second chart", bundle: bundle)
  }
}
