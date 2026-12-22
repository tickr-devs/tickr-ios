import Foundation

/// Texts of the Today ring's legend (board PTodayRing).
extension L10n {
  /// The Today ring's legend, its closed trades' part: "Closed −$37.84".
  public static func dayPartsClosed(_ amount: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayParts.closed", defaultValue: "Closed \(amount)", bundle: bundle)
  }
  /// The Today ring's legend, its open positions' part at their current price: "Open +$158.90".
  public static func dayPartsOpen(_ amount: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.dayParts.open", defaultValue: "Open \(amount)", bundle: bundle)
  }
}
