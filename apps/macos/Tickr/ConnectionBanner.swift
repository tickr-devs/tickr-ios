import SwiftUI
import TickrDesign
import TickrKit

/// What every section says about the link to the bot (TickrKit `ConnectionState`), above the
/// section's screen: the connection card (board ConnCard) over the last known data (drawn dimmer,
/// RootView), or over the section's own empty cards when nothing was read yet; nothing while the
/// link is fine. Commands stay off while it shows (`commandsEnabled`).
struct ConnectionBanner: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(AppModel.self) private var model

  var body: some View {
    if let message = model.connectionMessage {
      ConnectionCard(message, address: model.baseURL.host() ?? "",
        tryNow: { _ = await model.refreshStatus() }, signIn: { await DeviceSignOut.run() })
      .padding([.horizontal, .top], Tokens.Space.l)
      .transition(.moving(from: .top, reduceMotion: reduceMotion))
    }
  }
}

extension View {
  /// Sets what every `ReadFailureNote` and card below says: while the link to the bot is down,
  /// cards say nothing of it and leave the failure to the connection banner; when nothing was
  /// ever read, they show their quiet outline. Set on each scene's root.
  func readFailureContext(_ model: AppModel) -> some View {
    environment(\.readFailureContext, ReadFailureContext(connectionDown: model.connectionState.failure != nil,
      noData: model.connectionState.isNeverConnected, detailsLabel: ConnectionMessage.detailsLabel,
      waiting: ConnectionMessage.waiting))
  }
}
