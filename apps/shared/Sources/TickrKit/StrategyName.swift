import Foundation

/// A strategy's name for a person: "Price action" for the bot's `price-action-v3`, never the raw
/// id on a screen (the board's "Model l2 12-01a"). An id this app does not
/// know reads as the bot sent it.
public enum StrategyName {
  /// The suffix the bot's ids carry for their generation ("-v1"); the version shown is the
  /// status's own `version`.
  static let generationMarker = "-v"

  /// The readable name of `id`.
  public static func title(_ id: String) -> String {
    known(id).map { String(localized: $0.title) } ?? id
  }

  /// The strategy `id` names when the app knows it, whatever its generation.
  static func known(_ id: String) -> Known? {
    let base = id.range(of: generationMarker, options: .backwards)
      .flatMap { Int(id[$0.upperBound...]) != nil ? String(id[..<$0.lowerBound]) : nil } ?? id
    return Known(rawValue: base)
  }

  /// The version a person reads: the id's generation and the status's own `version`, "3.2" for
  /// `price-action-v3` at version 2 (its values' second revision), so the generation the title
  /// leaves out is never lost; the version alone for an id without a generation, and for an id
  /// the app does not know, whose title is the id itself and already says its generation.
  public static func version(_ id: String, _ version: String) -> String {
    guard known(id) != nil, let marker = id.range(of: generationMarker, options: .backwards),
      let generation = Int(id[marker.upperBound...]) else { return version }
    return "\(generation)\(versionSeparator)\(version)"
  }

  /// Between the generation and the values' version ("3.2").
  static let versionSeparator = "."

  /// The strategies the apps can name.
  enum Known: String {
    case priceAction = "price-action"

    var title: LocalizedStringResource {
      switch self {
      case .priceAction: L10n.strategyPriceAction
      }
    }
  }
}
