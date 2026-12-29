import SwiftUI

/// A short line of facts joined by a middle dot ("400 at 2.41 · max loss $32.00"): on one line where it
/// fits, else a line for each fact without the dots, so none is left hanging at a line's end.
public struct PartsText: View {
  /// What stands between two facts of a line.
  static let separator = " · "

  let text: String

  public init(verbatim text: String) { self.text = text }

  public init(_ text: LocalizedStringResource) { self.init(verbatim: String(localized: text)) }

  /// The facts, each on its own line.
  static func stacked(_ text: String) -> String {
    text.components(separatedBy: separator).joined(separator: "\n")
  }

  public var body: some View {
    ViewThatFits(in: .horizontal) {
      Text(verbatim: text)
      Text(verbatim: Self.stacked(text))
        .fixedSize(horizontal: false, vertical: true)
        // Read as one line, with the pauses of its dots.
        .accessibilityLabel(Text(verbatim: text))
    }
  }
}
