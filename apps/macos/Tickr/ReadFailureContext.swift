import SwiftUI
import TickrDesign
import TickrKit

extension View {
  /// Sets what every `ReadFailureNote` and card below says: while the link to the bot is down,
  /// cards say nothing of it and leave the failure to the connection state (`ConnectionStatus`); when nothing was
  /// ever read, they show their quiet outline. Set on each scene's root.
  func readFailureContext(_ model: AppModel) -> some View {
    environment(\.readFailureContext, ReadFailureContext(connectionDown: model.connectionState.failure != nil,
      noData: model.connectionState.isNeverConnected, detailsLabel: ConnectionMessage.detailsLabel,
      waiting: ConnectionMessage.waiting))
  }
}
