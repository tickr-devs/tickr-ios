import SwiftUI
import TickrKit

/// The button library's Channel chip (mockup ButtonLib, p-notif): whether one alert goes to one
/// channel, shown as the channel's symbol. Off is a hairline outline with a dim symbol; on is the
/// channel's colour at `chipFill` with a `chipStroke` outline and a check badge in the corner. A
/// tap turns it (no hold: nothing is sent that cannot be turned back at once). The label is
/// VoiceOver's name ("Daily loss limit reached · Telegram"), read as a switch.
public struct ChannelChipStyle: ToggleStyle {
  /// The on chip's badge.
  static let checkSymbol = "checkmark"
  let channel: AlertChannel
  /// Whether this chip's change is on its way to the bot: drawn faded, never a spinner.
  let pending: Bool

  public init(_ channel: AlertChannel, pending: Bool) {
    self.channel = channel
    self.pending = pending
  }

  public func makeBody(configuration: Configuration) -> some View {
    Button {
      configuration.isOn.toggle()
    } label: {
      ChannelChipFace(channel: channel, isOn: configuration.isOn)
    }
    .buttonStyle(ChipPress())
    .opacity(pending ? Tokens.Opacity.medium : 1)
    #if os(iOS)
    .sensoryFeedback(.selection, trigger: configuration.isOn)
    #endif
    // VoiceOver and keyboard access get the system switch with its label: on, off, toggle.
    .accessibilityRepresentation {
      Toggle(isOn: configuration.$isOn) { configuration.label }
    }
  }
}

public extension ToggleStyle where Self == ChannelChipStyle {
  /// `.toggleStyle(.channelChip(.telegram, pending: false))`.
  static func channelChip(_ channel: AlertChannel, pending: Bool) -> ChannelChipStyle {
    ChannelChipStyle(channel, pending: pending)
  }
}

extension AlertChannel {
  /// The channel's own colour (`Palette.telegram`, `Palette.push`).
  var tint: Color {
    switch self {
    case .telegram: Palette.telegram
    case .push: Palette.push
    }
  }
}

/// The chip's face: the outline or the tinted fill, the symbol, the badge when on.
private struct ChannelChipFace: View {
  @Environment(\.isEnabled) private var enabled
  let channel: AlertChannel
  let isOn: Bool

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Notifications.chipRadius, style: .continuous)
    Image(systemName: channel.symbol)
      .font(Tokens.Notifications.chipFont)
      .foregroundStyle(isOn ? channel.tint : Palette.textQuaternary)
      .frame(width: Tokens.Notifications.chipWidth, height: Tokens.Notifications.chipHeight)
      .background { shape.fill(isOn ? channel.tint.opacity(Tokens.Notifications.chipFill) : .clear) }
      .overlay {
        shape.strokeBorder(isOn ? channel.tint.opacity(Tokens.Notifications.chipStroke) : Palette.separatorStrong,
          lineWidth: Tokens.Stroke.regular)
      }
      .overlay(alignment: .topTrailing) {
        Image(systemName: ChannelChipStyle.checkSymbol)
          .font(Tokens.Notifications.badgeFont)
          .foregroundStyle(Palette.onTile)
          .frame(width: Tokens.Notifications.badge, height: Tokens.Notifications.badge)
          .background { Circle().fill(channel.tint) }
          .offset(x: Tokens.Notifications.badgeOut, y: -Tokens.Notifications.badgeOut)
          .scaleEffect(isOn ? 1 : 0)
          .accessibilityHidden(true)
      }
      .opacity(enabled ? 1 : Tokens.Opacity.faint)
      .animation(Tokens.Motion.quick, value: isOn)
      #if os(iOS)
      // At least Apple's touch target around the smaller chip.
      .frame(minWidth: Tokens.Size.touchTarget, minHeight: Tokens.Size.touchTarget)
      #endif
      .contentShape(Rectangle())
  }
}

/// The chip shrinks a little while pressed.
private struct ChipPress: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed && !reduceMotion ? Tokens.Notifications.chipPressed : 1)
      .animation(Tokens.Motion.quick, value: configuration.isPressed)
  }
}
