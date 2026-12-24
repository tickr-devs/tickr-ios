import SwiftUI

public extension View {
  /// Keeps a sheet open while the question in it comes. A tap that aims at an answer before the sheet
  /// stopped rising lands on the page beside it, and a tap there closes a sheet: the question went with
  /// nothing sent, which looked like an answer. The sheet's own Cancel works all the time.
  func staysWhileItComes() -> some View {
    modifier(StaysWhileItComes())
  }
}

private struct StaysWhileItComes: ViewModifier {
  /// The question stood long enough to be read and aimed at.
  @State private var stands = false

  func body(content: Content) -> some View {
    content
      .interactiveDismissDisabled(!stands)
      .task {
        try? await Task.sleep(for: .seconds(Tokens.Hold.aimSeconds))
        stands = true
      }
  }
}
