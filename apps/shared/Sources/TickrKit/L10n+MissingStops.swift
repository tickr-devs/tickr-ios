import Foundation

/// The headline of several positions without a stop.
extension L10n {
  /// Headline start for two positions without a stop; arguments: their symbols.
  static func headlineTwoWithoutStop(_ first: String, _ second: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.twoWithoutStop",
      defaultValue: "Positions \(first) and \(second) have no verified stop. ", bundle: bundle)
  }
  /// Headline start for three or more positions without a stop; argument: how many.
  static func headlineManyWithoutStop(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.headline.manyWithoutStop",
      defaultValue: "\(count) positions have no verified stop. ", bundle: bundle)
  }
}
