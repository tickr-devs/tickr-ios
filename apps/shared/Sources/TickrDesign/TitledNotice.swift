import SwiftUI
import TickrKit

/// A state in its tone: a title with its symbol and a line under it, read by VoiceOver as one
/// element (board PBrokerAccount: "Switching to ···5502", "The bot has open trades").
public struct TitledNotice: View {
  let title: LocalizedStringResource
  let line: LocalizedStringResource
  let systemImage: String
  let tone: Tone
  @Environment(\.dynamicTypeSize) private var typeSize

  public init(_ title: LocalizedStringResource, line: LocalizedStringResource, systemImage: String, tone: Tone) {
    self.title = title
    self.line = line
    self.systemImage = systemImage
    self.tone = tone
  }

  public var body: some View {
    // A Label, so in a list the title starts where its rows' names do; at accessibility sizes,
    // where a list lays a Label out its own way, a stack keeps the symbol beside the title and
    // the line under the title's words.
    Group {
      if typeSize.isAccessibilitySize {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
          symbol
          words.frame(maxWidth: .infinity, alignment: .leading)
        }
      } else {
        Label { words } icon: { symbol }
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .combine)
  }

  private var symbol: some View {
    Image(systemName: systemImage)
      .font(Tokens.Typography.callout.weight(.semibold))
      .foregroundStyle(tone.text)
  }

  private var words: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(title)
        .font(Tokens.Typography.callout.weight(.semibold))
        .foregroundStyle(tone.text)
      Text(line)
        .font(Tokens.Typography.footnote)
        .foregroundStyle(Palette.textSecondary)
    }
  }
}
