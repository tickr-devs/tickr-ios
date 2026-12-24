import SwiftUI
import UIKit

/// Sets every screen, sheet and bar of the window in the language the app is shown in. Without it a
/// line of text is as tall as the tallest script among the device's languages (Thai) needs, and the
/// large title of a screen pushed over an inline bar opened collapsed. Stands behind the app's root;
/// the window hands the language on to all it holds, the sheets over it included.
struct TypesettingLanguage: UIViewRepresentable {
  func makeUIView(context: Context) -> Setter { Setter() }

  func updateUIView(_ setter: Setter, context: Context) {}

  /// An empty view that finds the window as it joins it, before the screens are first drawn.
  final class Setter: UIView {
    init() {
      super.init(frame: .zero)
      isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    override func didMoveToWindow() {
      super.didMoveToWindow()
      guard let window, let shown = Bundle.main.preferredLocalizations.first else { return }
      window.traitOverrides.typesettingLanguage = Locale.Language(identifier: shown)
    }
  }
}
