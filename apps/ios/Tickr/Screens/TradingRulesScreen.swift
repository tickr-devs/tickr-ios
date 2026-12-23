import SwiftUI
import TickrDesign
import TickrKit

/// Trading rules (mockup PRules, variant A), pushed from Settings on the iPhone and the iPad: the
/// shared `TradingRulesView` in this app's screen, and its history pushed from there.
struct TradingRulesScreen: View {
  @Environment(AppModel.self) private var model
  @State private var showsHistory = false

  var body: some View {
    Screen(TradingRulesText.title, back: L10n.Settings.title) {
      TradingRulesView(model.tradingRules, hours: model.jobs?.session, limits: model.account?.account.limitsInForce,
        reachable: model.fetchError == nil, owner: Self.owner, actions: model.tradingRulesActions) {
        showsHistory = true
      }
    }
    .dimsOwnContent()
    .navigationDestination(isPresented: $showsHistory) { TradingRulesHistoryScreen().pushedScreen() }
    .refreshable { await model.refreshTradingRules() }
    .task(id: model.connection.url) { await model.refreshTradingRules() }
    // The dollars in force are in the account document, read while this screen is open.
    .task(id: model.connection.url) { await model.followAccount() }
  }

  /// The check this device asks for before a looser rule.
  static var owner: OwnerCheckLook { OwnerCheckLook(name: Biometrics.name, symbol: Biometrics.symbol) }
}

/// The history of the changes, each opening the way back to the rules before it.
private struct TradingRulesHistoryScreen: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Screen(TradingRulesText.history, back: TradingRulesText.title) {
      TradingRulesHistoryView(model.tradingRules, reachable: model.fetchError == nil, owner: TradingRulesScreen.owner,
        actions: model.tradingRulesActions)
    }
    .refreshable { await model.refreshTradingRules() }
  }
}
