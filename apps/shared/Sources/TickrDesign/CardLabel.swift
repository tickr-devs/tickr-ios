import SwiftUI

/// The small uppercase monospaced section label used on every card. Its title is a localization
/// key (String Catalog), shown uppercase in the person's language.
public struct CardLabel: View {
  let title: Text
  let color: Color

  public init(_ title: LocalizedStringResource, color: Color = Palette.textLabel) {
    self.title = Text(title)
    self.color = color
  }

  /// Text that is already localized or is data (a symbol). Prefer the localized initializer.
  @_disfavoredOverload
  public init(_ text: String, color: Color = Palette.textLabel) {
    self.title = Text(verbatim: text)
    self.color = color
  }

  public var body: some View {
    title
      .textCase(.uppercase)
      .font(Tokens.Typography.label)
      .tracking(Tokens.Typography.labelTracking)
      .foregroundStyle(color)
      .accessibilityAddTraits(.isHeader)
  }
}
