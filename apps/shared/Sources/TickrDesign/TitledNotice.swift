import SwiftUI
import TickrKit

/// A state in its tone: a title with its symbol and a line under it, read by VoiceOver as one
/// element (board PBrokerAccount: "Switching to ···5502", "The bot has open trades").
public struct TitledNotice: View {
  let title: LocalizedStringResource
  let line: LocalizedStringResource
  let systemImage: String
  let tone: Tone

  public init(_ title: LocalizedStringResource, line: LocalizedStringResource, systemImage: String, tone: Tone) {
    self.title = title
    self.line = line
    self.systemImage = systemImage
    self.tone = tone
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Label { Text(title) } icon: { Image(systemName: systemImage) }
        .font(Tokens.Typography.callout.weight(.semibold))
        .foregroundStyle(tone.text)
      Text(line)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textSecondary)
    }
    .fixedSize(horizontal: false, vertical: true)
    .accessibilityElement(children: .combine)
  }
}
