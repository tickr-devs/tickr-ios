import SwiftUI
import TickrDesign
import TickrKit

// The pieces of the Settings window as the design draws it (board "macOS — Settings"):
// white cards on the pale background, each with its uppercase monospaced label inside, small rows
// and a monospaced footnote. The list of pages is `SettingsList`.

/// One section of a Settings pane as the design's card: the uppercase monospaced label inside
/// the card with an optional accessory at its right (a column legend, a badge), the rows, and an
/// optional monospaced footnote at the bottom.
struct SettingsCard<Content: View, Trailing: View>: View {
  let title: LocalizedStringResource
  let info: LocalizedStringResource?
  let footnote: Text?
  let footnoteColor: Color
  let content: Content
  let trailing: Trailing

  /// Corner radius of a Settings card, in points: the Mac's grouped-pane scale, as the
  /// Notifications pane's cards (`Tokens.Notifications.cardRadius`).
  static var radius: CGFloat { Tokens.Notifications.cardRadius }

  /// Symbol beside the label whose tooltip explains the card (`info`).
  static var infoSymbol: String { InfoCaption.infoSymbol }

  init(
    _ title: LocalizedStringResource, info: LocalizedStringResource? = nil, footnote: Text? = nil,
    footnoteColor: Color = Palette.textQuaternary,
    @ViewBuilder content: () -> Content, @ViewBuilder trailing: () -> Trailing
  ) {
    self.title = title
    self.info = info
    self.footnote = footnote
    self.footnoteColor = footnoteColor
    self.content = content()
    self.trailing = trailing()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      // In a narrow sheet the badges take a line under the title: beside it they were left one letter
      // of width.
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Tokens.Space.s) {
          heading
          Spacer(minLength: Tokens.Space.s)
          // Its own width: in a card just wide enough the row offered it an equal share, too little.
          trailing.fixedSize()
        }
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
          heading
          trailing
        }
      }
      content
      if let footnote {
        footnote
          .font(Tokens.Typography.callout)
          .foregroundStyle(footnoteColor)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, Tokens.Space.xxs)
      }
    }
    // Fills the height it is offered, so cards side by side in a row end level.
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    // Every card's padding, so a footer link (`FooterDetail`) reaches the card's edges.
    .padding(Tokens.Space.l)
    .tickrCard(radius: Self.radius)
  }

  private var heading: some View {
    HStack(spacing: Tokens.Space.xs) {
      CardLabel(title)
      if let info {
        // What the card is about, on hover, as the design's ⓘ beside the label.
        Image(systemName: Self.infoSymbol)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
          .plainTip(info)
          .accessibilityLabel(Text(info))
      }
    }
  }
}

extension SettingsCard where Trailing == EmptyView {
  init(
    _ title: LocalizedStringResource, info: LocalizedStringResource? = nil, footnote: Text? = nil,
    footnoteColor: Color = Palette.textQuaternary, @ViewBuilder content: () -> Content
  ) {
    self.init(title, info: info, footnote: footnote, footnoteColor: footnoteColor, content: content) { EmptyView() }
  }
}

/// A row of a Settings card: the label in the secondary text colour, the value at the trailing
/// edge in monospace (the board's key–value rows).
struct SettingsRow<Value: View>: View {
  let label: Text
  let value: Value

  init(_ label: LocalizedStringResource, @ViewBuilder value: () -> Value) {
    self.label = Text(label)
    self.value = value()
  }

  init(_ label: Text, @ViewBuilder value: () -> Value) {
    self.label = label
    self.value = value()
  }

  var body: some View {
    // The value keeps one line; a long label wraps instead, as on the board.
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      label
        .font(Tokens.Typography.body)
        .foregroundStyle(Palette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: Tokens.Space.m)
      value
        .font(Tokens.Typography.bodyMono)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize()
    }
    .accessibilityElement(children: .combine)
  }
}

extension SettingsRow where Value == Text {
  /// A row whose value is data or an already localized word.
  init(_ label: LocalizedStringResource, value: String) {
    self.init(label) { Text(verbatim: value) }
  }
}

/// A switch of the app's own preferences with its title, in the design's switch colours.
struct SwitchRow: View {
  let title: LocalizedStringResource
  @Binding var isOn: Bool

  init(_ title: LocalizedStringResource, isOn: Binding<Bool>) {
    self.title = title
    self._isOn = isOn
  }

  var body: some View {
    // The switch first, then its title, as on the board.
    HStack(spacing: Tokens.Space.m) {
      Toggle(isOn: $isOn) { Text(title) }
        .labelsHidden()
        .toggleStyle(.designSwitch(tint: Palette.accent))
      Text(title)
        .font(Tokens.Typography.body)
        .foregroundStyle(Palette.textSecondary)
        .accessibilityHidden(true)
    }
  }
}

/// A small tile on the sunken surface: a figure in bold monospace over its label (History), or a
/// dot, a label and a figure on one line (the bot's status timing).
struct StatTile: View {
  let value: String
  let label: LocalizedStringResource
  let dot: Color?
  @Environment(\.locale) private var locale
  @Environment(\.dynamicTypeSize) private var typeSize

  init(value: String, label: LocalizedStringResource) {
    self.value = value
    self.label = label
    self.dot = nil
  }

  init(dot: Color, label: LocalizedStringResource, value: String) {
    self.value = value
    self.label = label
    self.dot = dot
  }

  var body: some View {
    Group {
      if let dot, typeSize.isAccessibilitySize {
        // The words and the figure have no room beside each other: the figure goes under them.
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          PulseDot(dot, pulsing: false)
          VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            labelWords
              .font(Tokens.Typography.body)
              .foregroundStyle(Palette.textSecondary)
            Text(verbatim: value)
              .font(Tokens.Typography.bodyMono.weight(.bold))
              .foregroundStyle(Palette.textPrimary)
              .wholeAtLargestText()
          }
        }
      } else if let dot {
        HStack(spacing: Tokens.Space.s) {
          PulseDot(dot, pulsing: false)
          Text(label)
            .font(Tokens.Typography.body)
            .foregroundStyle(Palette.textSecondary)
          Spacer(minLength: Tokens.Space.s)
          Text(verbatim: value)
            .font(Tokens.Typography.bodyMono.weight(.bold))
            .foregroundStyle(Palette.textPrimary)
        }
      } else {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          Text(verbatim: value)
            .font(Tokens.Typography.metric)
            .foregroundStyle(Palette.textPrimary)
            .wholeAtLargestText()
          labelWords
            .font(Tokens.Typography.body)
            .foregroundStyle(Palette.textTertiary)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, Tokens.Space.m)
    .padding(.vertical, Tokens.Space.s)
    .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
      .strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin))
    .accessibilityElement(children: .combine)
  }

  /// The label on a line of its own, under a figure or over one: it wraps only between its words, and at the accessibility text sizes a word
  /// wider than the tile is written smaller.
  @ViewBuilder private var labelWords: some View {
    let words = WholeWords(labelText)
    if typeSize.isAccessibilitySize { SizedToFit { words } } else { words }
  }

  private var labelText: String {
    var label = label
    label.locale = locale
    return String(localized: label)
  }
}
