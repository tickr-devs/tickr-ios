import SwiftUI
import TickrDesign
import TickrKit

/// The design's "System" card in Settings › Advanced (GET /system, mockup v120): the shared `SystemPanel`
/// in this app's settings card, with the summary pill beside its title.
struct SystemSection: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SettingsCard(L10n.Settings.rightNow) {
      if let system = model.system { SystemPill(system, silent: model.botSilent) }
    } content: {
      if let system = model.system {
        SystemPanel(system, silent: model.botSilent, now: model.botNow)
      } else if let error = model.systemError {
        ReadFailureNote(SystemText.readFailed, detail: error, standsAlone: true)
      } else {
        SystemPanelLoading()
      }
    }
  }
}
