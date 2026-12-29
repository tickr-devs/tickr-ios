import SwiftUI

/// A short line of facts joined by a middle dot ("400 at 2.41 · max loss $32.00"): on one line where it
/// fits, else on two, the first as full as it goes, else a line for each fact. A dot stands only between
/// two facts of one line, so none is left hanging at a line's end and no fact is broken while it fits.
public struct PartsText: View {
  /// What stands between two facts of a line.
  static let separator = " · "

  let text: String

  public init(verbatim text: String) { self.text = text }

  public init(_ text: LocalizedStringResource) { self.init(verbatim: String(localized: text)) }

  /// The ways to break the line between its facts, the widest first line first: on two lines, then a
  /// line for each fact.
  static func broken(_ text: String) -> [String] {
    let facts = text.components(separatedBy: separator)
    let pairs: [String] = facts.indices.dropFirst().reversed().map { first in
      [facts[..<first], facts[first...]].map { $0.joined(separator: separator) }.joined(separator: "\n")
    }
    let stacked = facts.joined(separator: "\n")
    return pairs.contains(stacked) ? pairs : pairs + [stacked]
  }

  public var body: some View {
    ViewThatFits(in: .horizontal) {
      Text(verbatim: text)
      ForEach(Self.broken(text), id: \.self) { lines in
        Text(verbatim: lines)
          .fixedSize(horizontal: false, vertical: true)
          // Read as one line, with the pauses of its dots.
          .accessibilityLabel(Text(verbatim: text))
      }
    }
  }
}
