import SwiftUI

extension View {
  /// On a sheet's content: closes the sheet as the phone turns onto its side, before the turned screen is laid
  /// out. A sheet closed later, by its binding or once the turn has ended, stayed over the whole screen of a
  /// large iPhone: the system re-presents it for the turned screen meanwhile. `active` is false where the
  /// turned screen shows the same sheet.
  @ViewBuilder
  func closesOnTurn(_ active: Bool, close: @escaping @MainActor () -> Void) -> some View {
    #if os(iOS)
    background(TurnWatch(active: active, close: close))
    #else
    self
    #endif
  }
}

#if os(iOS)
/// Hears of a turn before SwiftUI does.
private struct TurnWatch: UIViewControllerRepresentable {
  let active: Bool
  let close: @MainActor () -> Void

  final class Watcher: UIViewController {
    var active = false
    var close: @MainActor () -> Void = {}

    /// A turn moves the screen's contents by a transform; a sheet dragged to another height does not.
    /// An iPad keeps its sheets: its narrow window is as narrow once it is turned.
    override func viewWillTransition(to size: CGSize, with coordinator: any UIViewControllerTransitionCoordinator) {
      super.viewWillTransition(to: size, with: coordinator)
      guard active, traitCollection.userInterfaceIdiom == .phone, !coordinator.targetTransform.isIdentity else { return }
      dismiss(animated: false)
      close()
    }
  }

  func makeUIViewController(context: Context) -> Watcher { Watcher() }

  func updateUIViewController(_ watcher: Watcher, context: Context) {
    watcher.active = active
    watcher.close = close
  }
}
#endif
