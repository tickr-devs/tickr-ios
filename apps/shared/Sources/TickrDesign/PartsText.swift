import SwiftUI

/// A short line of one or more facts joined by a middle dot ("400 at 2.41 · max loss $32.00"): on one line where it
/// fits, else on two, the first as full as it goes, else a line for each fact. A dot stands only between
/// two facts of one line, so none is left hanging at a line's end and no fact is broken while it fits.
public struct PartsText: View {
  /// What stands between two facts of a line.
  static let separator = " · "

  let facts: [AttributedString]

  /// `facts` with their own colours; the text's style colours the rest and the dots.
  public init(_ facts: [AttributedString]) { self.facts = facts }

  /// The facts of `text`, joined by the dot already.
  public init(verbatim text: String) {
    self.init(text.components(separatedBy: Self.separator).map { AttributedString($0) })
  }

  public init(_ text: LocalizedStringResource) { self.init(verbatim: String(localized: text)) }

  /// The facts on one line.
  static func line(_ facts: some Sequence<AttributedString>, joinedBy separator: String = separator) -> AttributedString {
    var line = AttributedString()
    for (index, fact) in facts.enumerated() {
      if index > 0 { line += AttributedString(separator) }
      line += fact
    }
    return line
  }

  /// The ways to break the line between its facts, the widest first line first: on two lines, then a
  /// line for each fact.
  static func broken(_ facts: [AttributedString]) -> [AttributedString] {
    let newLine = "\n"
    let pairs: [AttributedString] = facts.indices.dropFirst().reversed().map { first in
      line([line(facts[..<first]), line(facts[first...])], joinedBy: newLine)
    }
    let stacked = line(facts, joinedBy: newLine)
    return pairs.contains(stacked) ? pairs : pairs + [stacked]
  }

  public var body: some View {
    let whole = Self.line(facts)
    ViewThatFits(in: .horizontal) {
      Text(whole)
      // Known by their place, not their words: a changed figure changes its text in place, so a
      // numeric transition set on the line runs on a broken one too.
      ForEach(Array(Self.broken(facts).enumerated()), id: \.offset) { _, lines in
        Text(lines)
          .fixedSize(horizontal: false, vertical: true)
          // Read as one line, with the pauses of its dots.
          .accessibilityLabel(Text(whole))
      }
    }
  }
}
