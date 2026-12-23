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
      .overlay(alignment: .topTrailing) { ChipBadge(channel: channel, shown: isOn) }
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

/// The check badge in an on chip's corner, in the channel's colour.
private struct ChipBadge: View {
  let channel: AlertChannel
  let shown: Bool

  var body: some View {
    Image(systemName: ChannelChipStyle.checkSymbol)
      .font(Tokens.Notifications.badgeFont)
      .foregroundStyle(Palette.onTile)
      .frame(width: Tokens.Notifications.badge, height: Tokens.Notifications.badge)
      .background { Circle().fill(channel.tint) }
      .offset(x: Tokens.Notifications.badgeOut, y: -Tokens.Notifications.badgeOut)
      .scaleEffect(shown ? 1 : 0)
      .accessibilityHidden(true)
  }
}

/// The big Channel chip on a group card (ButtonLib "Channel chip", big): every alert of the card
/// on one channel, with the channel's name and "All N", "k of N" or "Off". All on is the channel's
/// colour with the check badge, some on a tinted outline, none a hairline. A tap turns every alert
/// of the card on, or off when all are on, as one change (`AlertRouting.set(all:)`).
public struct GroupChannelChip: View {
  @Environment(\.isEnabled) private var enabled
  let channel: AlertChannel
  let on: Int
  let count: Int
  let pending: Bool
  let name: Text
  let action: () -> Void

  /// `on` of `count` alerts go to `channel`; `name` is VoiceOver's ("Trading · Telegram").
  public init(_ channel: AlertChannel, on: Int, of count: Int, pending: Bool, name: Text, action: @escaping () -> Void) {
    self.channel = channel
    self.on = on
    self.count = count
    self.pending = pending
    self.name = name
    self.action = action
  }

  private var all: Bool { on == count }

  private var state: LocalizedStringResource {
    if all { return AlertText.groupAll(count) }
    return on == 0 ? AlertText.groupOff : AlertText.groupSome(on, count)
  }

  public var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Notifications.bigChipRadius, style: .continuous)
    Button(action: action) {
      HStack(spacing: Tokens.Space.s) {
        Image(systemName: channel.symbol)
          .font(Tokens.Notifications.chipFont)
          .foregroundStyle(on == 0 ? Palette.textQuaternary : channel.tint)
        VStack(alignment: .leading, spacing: 0) {
          Text(channel.title)
            .font(Tokens.Typography.callout.weight(.semibold))
            .foregroundStyle(Palette.textPrimary)
          Text(state)
            .font(Tokens.Typography.caption)
            .foregroundStyle(Palette.textTertiary)
            .contentTransition(.numericText())
        }
        .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, Tokens.Notifications.bigChipPadding)
      .padding(.vertical, Tokens.Space.xs)
      // As tall as the chip beside it, whose words may take one line more.
      .frame(maxWidth: .infinity, minHeight: Tokens.Notifications.bigChipHeight, maxHeight: .infinity)
      .background { shape.fill(all ? channel.tint.opacity(Tokens.Notifications.chipFill) : .clear) }
      .overlay { shape.strokeBorder(outline, lineWidth: Tokens.Stroke.regular) }
      .overlay(alignment: .topTrailing) { ChipBadge(channel: channel, shown: all) }
      .opacity(enabled ? 1 : Tokens.Opacity.faint)
      .animation(Tokens.Motion.quick, value: on)
      .contentShape(shape)
    }
    .buttonStyle(ChipPress())
    .opacity(pending ? Tokens.Opacity.medium : 1)
    #if os(iOS)
    .sensoryFeedback(.selection, trigger: on)
    #endif
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(name)
    .accessibilityValue(Text(state))
    .accessibilityHint(Text(all ? AlertText.groupChipOffHint : AlertText.groupChipOnHint))
    .accessibilityAddTraits(.isButton)
  }

  private var outline: Color {
    if all { return channel.tint.opacity(Tokens.Notifications.chipStroke) }
    return on == 0 ? Palette.separatorStrong : channel.tint.opacity(Tokens.Notifications.bigChipSome)
  }
}
