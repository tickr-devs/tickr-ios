import Foundation
import TickrKit

/// This device's check of the owner, as the hold card shows it: "Face ID" and its symbol.
public struct OwnerCheckLook: Hashable, Sendable {
  public let name: String
  public let symbol: String

  /// `symbol`: a lock where the device names none of its own.
  public init(name: String, symbol: String? = nil) {
    self.name = name
    self.symbol = symbol ?? RuleSymbol.lock
  }
}

/// This device's check of the owner before a looser rule, for screens that more than one device
/// shows: its look and the check itself, with the reason the device says.
public struct RulesOwner {
  public let look: OwnerCheckLook
  public let check: @MainActor (String) async -> OwnerCheck

  public init(look: OwnerCheckLook, check: @escaping @MainActor (String) async -> OwnerCheck) {
    self.look = look
    self.check = check
  }

  /// Until the device has set its own: nothing that needs the owner is sent.
  public static var unset: RulesOwner {
    let name = String(localized: CommandCardText.password)
    return RulesOwner(look: OwnerCheckLook(name: name)) { _ in
      .unavailable(String(localized: TradingRulesText.checkFailed(name)))
    }
  }
}
