import SwiftUI
import Testing
@testable import TickrDesign

@Suite struct PartsTextTests {
  @Test("Broken over lines, no dot is left at a line's end")
  func broken() {
    #expect(PartsText.broken("400 at 2.41 · max loss $32.00") == ["400 at 2.41\nmax loss $32.00"])
    #expect(PartsText.broken("400 at 2.41") == ["400 at 2.41"])
    #expect(PartsText.broken("22.34 · trigger 22.48 · 0.14 to go") == [
      "22.34 · trigger 22.48\n0.14 to go", "22.34\ntrigger 22.48 · 0.14 to go", "22.34\ntrigger 22.48\n0.14 to go",
    ])
  }

  #if os(macOS)
  /// What rounding a size to the screen's pixels may add, in points.
  static let rounding: CGFloat = 1

  @MainActor @Test("One line where it fits, a line for each fact where it does not")
  func lines() {
    func height(_ view: some View, width: CGFloat) -> CGFloat {
      NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }
    let text = "400 at 2.41 · max loss $32.00"
    let whole = NSHostingController(rootView: Text(verbatim: text)).sizeThatFits(in: CGSize(
      width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude))
    let two = height(Text(verbatim: "1\n2"), width: whole.width)
    #expect(abs(height(PartsText(verbatim: text), width: whole.width + Self.rounding) - whole.height) <= Self.rounding)
    #expect(abs(height(PartsText(verbatim: text), width: whole.width - 2 * Self.rounding) - two) <= Self.rounding)
  }
  #endif
}
