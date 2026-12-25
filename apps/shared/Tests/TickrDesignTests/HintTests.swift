import SwiftUI
import Testing
@testable import TickrDesign

/// A hint made on demand (`hint(made:)`) costs nothing while it does not show.
@MainActor @Suite struct HintTests {
  private static let side: CGFloat = 40

  @Test func wordsAreNotMadeWhileTheHintIsHidden() {
    var made = 0
    let view = Color.black
      .frame(width: Self.side, height: Self.side)
      .hint(made: {
        made += 1
        return Text(verbatim: "Why")
      })
      .hintHost()
    #expect(ImageRenderer(content: view).cgImage != nil)
    #expect(made == 0)
  }
}
