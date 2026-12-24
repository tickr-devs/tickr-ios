import SwiftUI

/// A figure that must stay whole on its line at the largest text sizes: at the reader's own text
/// size where it fits the width given, else at the largest smaller size that does. A seven-digit
/// amount at the largest size is wider than an iPhone.
public struct SizedToFit<Content: View>: View {
  let content: Content

  public init(@ViewBuilder content: () -> Content) { self.content = content() }

  public var body: some View {
    ViewThatFits(in: .horizontal) {
      content
      content.dynamicTypeSize(...SizedToFitSteps.middle)
      content.dynamicTypeSize(...SizedToFitSteps.least)
    }
  }
}

/// The smaller sizes tried; kept outside the generic type, which cannot hold statics.
enum SizedToFitSteps {
  static let middle = DynamicTypeSize.accessibility2
  static let least = DynamicTypeSize.xxLarge
}

/// Text that breaks between its words, never inside one: its least width is its longest word's, so
/// a `SizedToFit` around it knows when even that is too wide.
public struct WholeWords: View {
  let text: String

  public init(_ text: String) { self.text = text }

  public var body: some View {
    ZStack(alignment: .topLeading) {
      // Never drawn: gives the text the width of its longest word.
      VStack(spacing: 0) {
        ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { _, word in
          Text(verbatim: String(word)).fixedSize()
        }
      }
      .frame(height: 0)
      .hidden()
      Text(verbatim: text)
        .fixedSize(horizontal: false, vertical: true)
        .frame(minWidth: 0, idealWidth: 0, alignment: .leading)
    }
  }
}
