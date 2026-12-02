#if os(macOS)
import SwiftUI
import Testing
@testable import TickrDesign

@MainActor @Suite struct WordmarkTests {
  /// How far the drawn width may stand from the measured one, in points: the text's measure and the
  /// pixel rounding differ by well under this, the "t" alone by the width of "ickr.bot".
  static let widthTolerance: CGFloat = 2

  @Test("A whole wordmark has its whole width in its first layout, as a navigation bar sizes its slot then")
  func wholeFromTheFirstLayout() {
    for height in [Tokens.Size.wordmark, Tokens.Size.wordmarkSmall, Tokens.Size.wordmarkLaunch] {
      let drawn = ImageRenderer(content: Wordmark(height: height).fixedSize()).nsImage?.size ?? .zero
      #expect(abs(drawn.width - Wordmark.width(height: height)) <= Self.widthTolerance)
    }
  }
}
#endif
