import SwiftUI
import TickrDesign
import TickrKit
import TickrScreens

/// Notifications (mockup p-notif: IOSNotif on the iPhone and a narrow iPad window, IPadNotif on a
/// wide one), pushed from Settings: the shared `NotificationSettingsView` in this app's
/// screen. Each chip is one change sent to the bot at once.
struct NotificationsView: View {
  @Environment(AppModel.self) private var model
  /// The screen's width: a wide one (an iPad at the accessibility text sizes, which
  /// shows this app's screens) gets the wide layout.
  @State private var width: CGFloat = 0
  @State private var permission = Container.shared.notificationPermission()

  var body: some View {
    let routing = model.alertRouting
    Screen(AlertText.title, back: L10n.Settings.title) {
      // The design's line under the large title, in the content: the system's subtitle turned the
      // bar inline and hid the "‹ Settings" capsule.
      Text(AlertText.subtitle)
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
      // Off on this device: said first, since no choice below reaches it until they are on.
      // At a development address nobody signed in, so nobody is asked.
      if model.connection.signedIn, permission.isOff { offCard }
      if let alerts = routing.alerts {
        NotificationSettingsView(alerts, routing: routing, wide: width >= Tokens.Notifications.wideWidth) { cell, on in
          Task { await model.setAlertRoute(cell, on: on) }
        } changeAll: { cells, on in
          Task { await model.setAlertRoutes(cells, on: on) }
        }
      } else if let error = routing.readError {
        ReadFailureNote(AlertText.readFailed, detail: error, standsAlone: true)
      } else {
        NotificationSettingsLoading()
      }
    }
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .refreshable { await model.refreshAlerts() }
    .task(id: model.connection.url) { await model.refreshAlerts() }
    .task { await permission.refresh() }
  }

  /// "Notifications · Off" (board PushAsk): it opens the screen that asks, or the system's settings
  /// once the system was told no.
  private var offCard: some View {
    Button { permission.turnOn() } label: {
      SettingsRow(L10n.Notifications.row, systemImage: SettingsView.notificationsSymbol, tone: .warning) {
        StatusPill(L10n.Notifications.off, tone: .warning)
      } subtitle: {
        Text(L10n.Notifications.rowLine)
      }
      .padding(Tokens.Space.m)
      .contentShape(Rectangle())
      .tickrCard()
    }
    .buttonStyle(.plain)
  }
}
