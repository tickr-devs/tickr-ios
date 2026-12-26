import SwiftUI
import TickrDesign
import TickrKit

/// Beside the configuration card's title: whether the file loads and whether it is what runs. The two
/// take a line each where they do not fit beside each other, at the accessibility text sizes: in one
/// row the first took its width and the second's words broke in the middle.
struct ConfigBadges: View {
  let valid: Bool
  let changedSinceStart: Bool

  var body: some View {
    ChipFlow {
      // Valid or not: a state with its word, as on both apps' Settings boards ("✓ VALID").
      StatusPill(valid ? L10n.Settings.configValid : L10n.Settings.configInvalid,
        systemImage: valid ? Symbols.passed : Symbols.failed, tone: valid ? .profit : .loss)
      if changedSinceStart {
        Badge(L10n.Settings.configChanged, tone: .warning).hint(L10n.Settings.configChangedHint)
      } else {
        Badge(L10n.Settings.configSame, tone: .neutral)
      }
    }
  }
}
