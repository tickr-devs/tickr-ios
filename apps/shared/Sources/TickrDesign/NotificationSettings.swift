import SwiftUI
import TickrKit

// The notification settings screen on both apps (GET /alerts, PUT /alerts/routing; mockup p-notif
// variant A: IOSNotif, MacNotif, IPadNotif): a health line for the channels, the Urgent card with
// every alert that is always on, then one card per group the owner can switch, each opening to its
// alerts with a Channel chip per channel. `wide` (the Mac, a wide iPad window) puts the
// Urgent card's sample beside its words, its themes in columns and the group cards side by side.
// Each app gives the screen its title, its scrolling and its first read.

public struct NotificationSettingsView: View {
  let alerts: AlertsV1
  let routing: AlertRouting
  let wide: Bool
  let change: (AlertCell, Bool) -> Void
  let changeAll: ([AlertCell], Bool) -> Void

  /// `change`: send one cell's new value; `changeAll`: send a group card's cells on one channel
  /// as one change (the app's model calls `AlertRouting.set` with its client).
  public init(
    _ alerts: AlertsV1, routing: AlertRouting, wide: Bool, change: @escaping (AlertCell, Bool) -> Void,
    changeAll: @escaping ([AlertCell], Bool) -> Void
  ) {
    self.alerts = alerts
    self.routing = routing
    self.wide = wide
    self.change = change
    self.changeAll = changeAll
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Notifications.cardGap) {
      // The line while every channel works; else the channels themselves, never both, since the
      // line would only repeat the first row.
      if !alerts.allChannelsWork, !alerts.channels.isEmpty {
        channels
      } else {
        AlertHealthLine(alerts)
      }
      if alerts.routingCause != nil {
        InfoCaption(AlertText.routingUnusable, systemImage: Symbols.failure, tone: .warning)
      }
      if let error = routing.changeError {
        InfoCaption(Text(AlertText.notChanged(error)), systemImage: Symbols.failure, tone: .warning)
      }
      if !alerts.lockedKinds.isEmpty {
        UrgentAlertsCard(alerts: alerts, wide: wide)
      }
      groups
      Text(AlertText.appliesNext)
        .font(Tokens.Notifications.footerFont)
        .foregroundStyle(Palette.textQuaternary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  /// Each channel with what the morning check proved, shown only while one is not known to work:
  /// its symbol, its name and state, and where it goes, as plain lines that wrap.
  private var channels: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      ForEach(alerts.channels, id: \.channel) { channel in
        HStack(alignment: .top, spacing: Tokens.Space.m) {
          Image(systemName: channel.channel.symbol)
            .font(Tokens.Typography.caption.weight(.semibold))
            .foregroundStyle(Palette.onTile)
            .frame(width: Tokens.Size.iconButtonCompact, height: Tokens.Size.iconButtonCompact)
            .background {
              RoundedRectangle(cornerRadius: Tokens.Radius.small, style: .continuous).fill(channel.channel.tint)
            }
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            Text(channel.channel.title)
              .font(Tokens.Typography.body.weight(.semibold))
              .foregroundStyle(Palette.textPrimary)
            Text(channel.state)
              .font(Tokens.Typography.callout)
              .foregroundStyle(channel.health.tone == .neutral ? Palette.textTertiary : channel.health.tone.text)
            Text(channel.channel.note)
              .font(Tokens.Typography.caption)
              .foregroundStyle(Palette.textQuaternary)
          }
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
      }
    }
    .padding(Tokens.Notifications.cardPadding)
    .tickrCard(radius: Tokens.Notifications.cardRadius)
  }

  @ViewBuilder private var groups: some View {
    let sections = alerts.switchableGroups
    if wide {
      LazyVGrid(columns: [GridItem(.flexible(), spacing: Tokens.Notifications.cardGap, alignment: .top),
        GridItem(.flexible(), alignment: .top)], alignment: .leading, spacing: Tokens.Notifications.cardGap) {
        ForEach(sections, id: \.group) { section in
          card(section)
        }
      }
    } else {
      ForEach(sections, id: \.group) { section in
        card(section)
      }
    }
  }

  private func card(_ section: (group: AlertGroup, kinds: [AlertKindV1])) -> some View {
    AlertGroupCard(group: section.group, kinds: section.kinds, alerts: alerts, routing: routing, change: change,
      changeAll: changeAll)
  }
}

// MARK: - health

extension AlertsV1 {
  /// The channels' state together: green when each works, amber when a morning check failed,
  /// grey when nothing says yet.
  var health: SystemCard.Health {
    if allChannelsWork { return .good }
    if channels.contains(where: { $0.health == .attention }) { return .attention }
    if channels.contains(where: { $0.health == .unknown }) { return .unknown }
    return .idle
  }
}

/// "● Telegram and push both work", or the first channel not known to work with its state, in the
/// channels' colour: on the screen and on the Settings row that opens it.
public struct AlertHealthLine: View {
  let alerts: AlertsV1

  public init(_ alerts: AlertsV1) { self.alerts = alerts }

  public var body: some View {
    if let text {
      let colour = alerts.health.tone == .neutral ? Palette.textQuaternary : alerts.health.tone.fill
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        Circle()
          .fill(colour)
          .frame(width: Tokens.Size.dot, height: Tokens.Size.dot)
          .background { Circle().fill(colour.opacity(Tokens.Notifications.chipFill)).padding(-Tokens.Space.xs) }
          .accessibilityHidden(true)
        text
          .font(Tokens.Notifications.healthFont)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .accessibilityElement(children: .combine)
    }
  }

  private var text: Text? {
    if alerts.allChannelsWork {
      guard alerts.channels.count == 1, let only = alerts.channels.first else { return Text(AlertText.allWork) }
      return Text(AlertText.oneWorks(String(localized: only.channel.title)))
    }
    guard let first = alerts.channels.first(where: { !$0.configured }) else { return nil }
    return Text(AlertText.channelState(String(localized: first.channel.title), String(localized: first.state)))
  }
}

// MARK: - a switchable group

extension AlertGroup {
  /// The group card's line under its title, its tile's symbol and its gradient's two colours.
  var note: LocalizedStringResource {
    switch self {
    case .critical: AlertText.criticalNote
    case .trading: AlertText.tradingNote
    case .day: AlertText.dayNote
    case .lab: AlertText.labNote
    }
  }

  var symbol: String {
    switch self {
    case .critical: NotificationSymbol.soon
    case .trading: NotificationSymbol.trading
    case .day: NotificationSymbol.day
    case .lab: NotificationSymbol.lab
    }
  }

  var gradient: (top: Color, bottom: Color) {
    switch self {
    case .critical: (Palette.soonTop, Palette.soonBottom)
    case .trading: (Palette.tradingTop, Palette.tradingBottom)
    case .day: (Palette.dayTop, Palette.dayBottom)
    case .lab: (Palette.labTop, Palette.labBottom)
    }
  }
}

/// A group the owner can switch: its tile, name, count and line, a big Channel chip per channel
/// (every alert of the card at once, sent as one batch change, never a run of single changes),
/// and "Choose for each alert ›" opening its alerts, each with a Channel chip per channel.
struct AlertGroupCard: View {
  @State private var open = false
  let group: AlertGroup
  let kinds: [AlertKindV1]
  let alerts: AlertsV1
  let routing: AlertRouting
  let change: (AlertCell, Bool) -> Void
  let changeAll: ([AlertCell], Bool) -> Void

  var body: some View {
    NotificationCard(title: group.title, count: kinds.count, symbol: group.symbol, gradient: group.gradient) {
      EmptyView()
    } content: {
      Text(group.note)
        .font(Tokens.Notifications.noteFont)
        .foregroundStyle(Palette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
      // Side by side; one above the other when the words do not fit (large text).
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Tokens.Space.s) { groupChips }
        VStack(spacing: Tokens.Space.s) { groupChips }
      }
      Disclosure(title: Text(AlertText.chooseEach), open: $open) {
        VStack(spacing: 0) {
          ForEach(Array(kinds.enumerated()), id: \.element.kind) { index, kind in
            if index > 0 { Divider().overlay(Palette.separator) }
            row(kind)
          }
        }
      }
    }
  }

  private var groupChips: some View {
    ForEach(alerts.columns, id: \.self) { channel in
      let cells = kinds.map { AlertCell(kind: $0.kind, channel: channel) }
      let on = routing.onCount(kinds, channel)
      let name = AlertText.groupChip(String(localized: group.title), String(localized: channel.title))
      GroupChannelChip(channel, on: on, of: kinds.count, pending: cells.contains { routing.pending[$0] != nil },
        name: Text(name)) {
        // All on turns all off; otherwise every alert of the card goes on.
        changeAll(cells, on != kinds.count)
      }
      .disabled(!alerts.canChange(channel))
    }
  }

  private func row(_ kind: AlertKindV1) -> some View {
    HStack(spacing: Tokens.Space.s) {
      Text(AlertText.kind(kind.kind))
        .font(Tokens.Typography.body)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      ForEach(alerts.columns, id: \.self) { channel in
        chip(kind, channel)
      }
    }
    .padding(.vertical, Tokens.Space.xs)
  }

  private func chip(_ kind: AlertKindV1, _ channel: AlertChannel) -> some View {
    let key = AlertCell(kind: kind.kind, channel: channel)
    let name = AlertText.chip(String(localized: AlertText.kind(kind.kind)), String(localized: channel.title))
    return Toggle(isOn: Binding(get: { routing.isOn(kind, channel) }, set: { change(key, $0) })) {
      Text(name)
    }
    // One change at a time: a tap while one is on its way changes nothing (`AlertRouting.set`).
    .toggleStyle(.channelChip(channel, pending: routing.pending[key] != nil))
    .disabled(!alerts.canChange(channel))
  }
}
