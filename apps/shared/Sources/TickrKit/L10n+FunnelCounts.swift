import Foundation

/// Words beside the funnel's counts, shared by both apps, in English with their Spanish translation
/// in Resources/Localizable.xcstrings (docs/design-system.md, rule 2).
extension L10n {
  /// Symbols a stage dropped: "−7".
  public static func funnelDropped(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.funnel.dropped", defaultValue: "−\(count)", bundle: bundle)
  }
  /// Symbols a stage has not decided yet: "5 wait".
  public static func funnelWaiting(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.funnel.waiting", defaultValue: "\(count) wait", bundle: bundle)
  }
  /// Buys, when a symbol was bought more than once: "8 buys".
  public static func funnelBuys(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.funnel.buys", defaultValue: "\(count) buys", bundle: bundle)
  }
}
