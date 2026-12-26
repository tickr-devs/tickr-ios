import Foundation
import TickrDesign
import TickrKit

extension AppModel {
  /// Sets this model to ask the owner after a card's hold only where `needsOwner` says so, by the
  /// status it shows: Touch ID or the password on the Mac (`MacOwner`), Face ID or the passcode on
  /// the iPad (`RegularScreens`). `name` is the check as a card names it, `ask` the check itself,
  /// with the command's title as its reason. A failed or cancelled check sends nothing.
  func protect(name: String, ask: @escaping @MainActor (String) async -> Bool) {
    ownerName = name
    ownerCheck = { [weak self] command, title in
      guard let self else { return false }
      guard Self.needsOwner(command, live: tradesLive) else { return true }
      return await ask(title)
    }
  }

  /// What the trading rules' cards ask for, each sent once to the bot; a looser rule asks the owner
  /// first (`rulesOwner`).
  var tradingRulesActions: TradingRulesActions {
    let owner = rulesOwner
    let confirm: @MainActor () async -> OwnerCheck = { await owner.check(String(localized: TradingRulesText.reason)) }
    return TradingRulesActions { [weak self] rule, value in
      guard let self else { return false }
      return await tradingRules.set(rule, to: value, client: client, confirm: confirm)
    } cancelWaiting: { [weak self] rule in
      guard let self else { return false }
      return await tradingRules.cancelWaiting(rule, client: client)
    } putBack: { [weak self] plan in
      guard let self else { return false }
      return await tradingRules.putBack(plan, client: client, confirm: confirm)
    }
  }
}
