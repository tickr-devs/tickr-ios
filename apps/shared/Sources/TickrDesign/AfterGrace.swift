import SwiftUI

/// A loader that shows only once its read has taken `Tokens.Loading.graceSeconds`: until then it
/// keeps its place, unseen, so an answer that comes quickly replaces the last one with no loader
/// frame between them.
public struct AfterGrace<Content: View>: View {
  let content: Content
  @State private var due = false

  public init(@ViewBuilder content: () -> Content) {
    self.content = content()
  }

  public var body: some View {
    content
      .opacity(due ? 1 : 0)
      .accessibilityHidden(!due)
      .task {
        try? await Task.sleep(for: .seconds(Tokens.Loading.graceSeconds))
        guard !Task.isCancelled else { return }
        due = true
      }
  }
}
