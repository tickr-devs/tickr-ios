import SwiftUI
import TickrDesign
import TickrKit

/// Notifications (mockup p-notif: IOSNotif on the iPhone and an iPad in a compact width, IPadNotif
/// in a regular one), pushed from Settings: the shared `NotificationSettingsView` in this app's
/// screen. Each chip is one change sent to the bot at once.
struct NotificationsView: View {
  @Environment(AppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var sizeClass

  var body: some View {
    let routing = model.alertRouting
    Screen(AlertText.title, back: L10n.Settings.title) {
      if let alerts = routing.alerts {
        NotificationSettingsView(alerts, routing: routing, wide: sizeClass == .regular) { cell, on in
          Task { await model.setAlertRoute(cell, on: on) }
        }
      } else if let error = routing.readError {
        ReadFailureNote(AlertText.readFailed, detail: error)
      } else {
        AlertRoutingPanelLoading()
      }
    }
    .navigationSubtitle(Text(AlertText.subtitle))
    .refreshable { await model.refreshAlerts() }
    .task(id: model.connection.url) { await model.refreshAlerts() }
  }
}
