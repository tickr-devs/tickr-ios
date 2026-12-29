import SwiftUI
import Testing
@testable import TickrDesign

@MainActor @Suite struct PartsTextTests {
  @Test("Broken over lines, no dot is left at a line's end")
  func broken() {
    func broken(_ text: String) -> [String] {
      PartsText.broken(PartsText(verbatim: text).facts).map { String($0.characters) }
    }
    #expect(broken("400 at 2.41 · max loss $32.00") == ["400 at 2.41\nmax loss $32.00"])
    #expect(broken("400 at 2.41") == ["400 at 2.41"])
    #expect(broken("22.34 · trigger 22.48 · 0.14 to go") == [
      "22.34 · trigger 22.48\n0.14 to go", "22.34\ntrigger 22.48 · 0.14 to go", "22.34\ntrigger 22.48\n0.14 to go",
    ])
  }

  @Test("A fact with a dot of its own is never broken at it, and keeps its colour")
  func ownColours() {
    var stop = AttributedString("stop 2.33 · verified")
    stop.swiftUI.foregroundColor = .green
    let lines = PartsText.broken([AttributedString("400 @ 2.41"), stop])
    #expect(lines.map { String($0.characters) } == ["400 @ 2.41\nstop 2.33 · verified"])
    #expect(lines.first?.runs.last?.swiftUI.foregroundColor == .green)
  }

  #if os(macOS)
  /// What rounding a size to the screen's pixels may add, in points.
  static let rounding: CGFloat = 1

  @Test("One line where it fits, a line for each fact where it does not")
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
