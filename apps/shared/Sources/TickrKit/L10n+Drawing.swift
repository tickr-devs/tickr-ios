import Foundation

/// Texts of the drawing tool on the chart.
public enum DrawingWords {
  static var bundle: LocalizedStringResource.BundleDescription { L10n.bundle }

  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.title", defaultValue: "Draw", bundle: bundle)
  }
  public static var choose: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.choose", defaultValue: "Choose a tool", bundle: bundle)
  }
  public static var trend: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.trend", defaultValue: "Trend line", bundle: bundle)
  }
  public static var level: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.level", defaultValue: "Level", bundle: bundle)
  }
  public static var ray: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.ray", defaultValue: "Ray", bundle: bundle)
  }
  public static var channel: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.channel", defaultValue: "Channel", bundle: bundle)
  }
  public static var area: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.area", defaultValue: "Area", bundle: bundle)
  }
  public static var fibonacci: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.fibonacci", defaultValue: "Fibonacci", bundle: bundle)
  }
  public static var delete: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.delete", defaultValue: "Delete this drawing", bundle: bundle)
  }
  public static var deleteAll: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.deleteAll", defaultValue: "Delete all drawings", bundle: bundle)
  }
  public static var hide: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.hide", defaultValue: "Hide drawings", bundle: bundle)
  }
  public static var show: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.show", defaultValue: "Show drawings", bundle: bundle)
  }
  public static var undo: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.undo", defaultValue: "Undo", bundle: bundle)
  }
  public static var cyan: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.cyan", defaultValue: "Cyan", bundle: bundle)
  }
  public static var amber: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.amber", defaultValue: "Amber", bundle: bundle)
  }
  public static var violet: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.violet", defaultValue: "Violet", bundle: bundle)
  }
  public static var orange: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.orange", defaultValue: "Orange", bundle: bundle)
  }
  public static var blue: LocalizedStringResource {
    LocalizedStringResource("kit.drawing.blue", defaultValue: "Blue", bundle: bundle)
  }
  /// In the tools, in place of Draw: the symbol's drawings on this device could not be read.
  public static func unreadable(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.drawing.unreadable",
      defaultValue: "The drawings of \(symbol) on this device could not be read, so drawing is off. They are kept as they are.",
      bundle: bundle)
  }
  /// "61.8%  12.34": a retracement and its price.
  public static func retracement(_ percent: String, _ price: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.drawing.retracement", defaultValue: "\(percent)  \(price)", bundle: bundle)
  }
}
